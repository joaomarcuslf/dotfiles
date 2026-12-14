#!/usr/bin/env bash
#
# Configures things that need personal data, after start.sh installed the tools.
#
# Usage:
#   ./setup.sh git      # git name/e-mail + GPG commit signing, opens GitHub to paste the key
#
# To add a new setup: write a `setup_<name>` function below and add
# "<name>|<Description>" to the SETUPS list at the bottom.

set -u

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$DOTFILES/scripts/common.sh"

# read_default <question> <default>: prints the answer, or the default if empty.
read_default() {
  local answer
  read -r -p "$1${2:+ [$2]}: " answer
  echo "${answer:-$2}"
}

# ---------------------------------------------------------------------------
# git: identity + GPG signing
# ---------------------------------------------------------------------------

# Prints the long ID of a usable (not revoked/expired) secret key for an e-mail.
gpg_key_for() {
  gpg --list-secret-keys --with-colons "<$1>" 2>/dev/null |
    awk -F: '$1 == "sec" && $2 !~ /[rei]/ { print $5; exit }'
}

setup_git() {
  has git || pkg_install git git git git
  has gpg || pkg_install "gnupg pinentry-mac" gnupg gnupg2 gnupg

  # Lets gpg ask for the passphrase in this terminal
  tty -s && export GPG_TTY="$(tty)"

  if [ "$OS" = Darwin ]; then
    # Passphrase prompt as a macOS dialog (can save it in the Keychain)
    local conf="$HOME/.gnupg/gpg-agent.conf"
    mkdir -p "$HOME/.gnupg" && chmod 700 "$HOME/.gnupg"
    if ! grep -q '^pinentry-program' "$conf" 2>/dev/null; then
      echo "pinentry-program $(brew --prefix)/bin/pinentry-mac" >>"$conf"
      gpgconf --kill gpg-agent
    fi
  fi

  info "Git identity"
  local name email
  name="$(read_default "Name" "$(git config --global user.name)")"
  email="$(read_default "E-mail (the same one as on GitHub)" "$(git config --global user.email)")"
  if [ -z "$name" ] || [ -z "$email" ]; then
    warn "Name and e-mail are required."
    return 1
  fi
  git config --global user.name "$name"
  git config --global user.email "$email"

  info "GPG key"
  local key
  key="$(gpg_key_for "$email")"
  if [ -n "$key" ]; then
    echo "Using your existing key $key for $email"
  else
    echo "Creating a new key for $name <$email>. Choose a passphrase when asked."
    gpg --quick-generate-key "$name <$email>" ed25519 sign never || return 1
    key="$(gpg_key_for "$email")"
    [ -n "$key" ] || { warn "Could not find the new key."; return 1; }
  fi

  git config --global user.signingkey "$key"
  git config --global commit.gpgsign true
  git config --global tag.gpgsign true
  git config --global gpg.program "$(command -v gpg)"

  # Also checks the passphrase works and caches it for the next commits
  if ! echo test | gpg --clearsign --local-user "$key" >/dev/null; then
    warn "Signing test failed. Check the passphrase and run this again."
    return 1
  fi
  echo "Git will now sign every commit and tag with $key"

  info "Add the key to GitHub"
  local url="https://github.com/settings/gpg/new"
  if gpg --armor --export "$key" | copy_to_clipboard; then
    echo "Your public key is in the clipboard."
  else
    echo "Could not copy it, so here it is. Copy everything below:"
    echo
    gpg --armor --export "$key"
    echo
  fi
  echo "In the page that opens: paste it into \"Key\" and click \"Add GPG key\"."
  read -r -p "Press Enter to open GitHub..." _
  open_url "$url" || echo "Open this page: $url"
}

# ---------------------------------------------------------------------------
# terminal: font of the GNOME Terminal default profile
# ---------------------------------------------------------------------------

setup_terminal() {
  if ! has gnome-terminal || ! has gsettings; then
    warn "GNOME Terminal not found. Hyper takes its font from .hyper.js."
    return 1
  fi
  local font profile schema
  font="$(read_default "Font and size" "Monaspace Neon 11")"
  if ! fc-list | grep -qi "${font% *}"; then
    warn "Font \"${font% *}\" is not installed. Try: ./start.sh monaspace (or firacode)"
    return 1
  fi
  profile="$(gsettings get org.gnome.Terminal.ProfilesList default | tr -d "'")"
  schema="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$profile/"
  gsettings set "$schema" use-system-font false
  gsettings set "$schema" font "$font"

  # One Dark colors. Bright black is gray, not the background, so
  # zsh-autosuggestions stays readable.
  gsettings set "$schema" use-theme-colors false
  gsettings set "$schema" background-color '#282C34'
  gsettings set "$schema" foreground-color '#ABB2BF'
  gsettings set "$schema" bold-color-same-as-fg true
  gsettings set "$schema" cursor-colors-set true
  gsettings set "$schema" cursor-background-color '#528BFF'
  gsettings set "$schema" cursor-foreground-color '#282C34'
  gsettings set "$schema" highlight-colors-set true
  gsettings set "$schema" highlight-background-color '#3E4451'
  gsettings set "$schema" highlight-foreground-color '#ABB2BF'
  gsettings set "$schema" palette "['#1E2127', '#E06C75', '#98C379', '#D19A66', '#61AFEF', '#C678DD', '#56B6C2', '#ABB2BF', '#5C6370', '#E06C75', '#98C379', '#D19A66', '#61AFEF', '#C678DD', '#56B6C2', '#FFFFFF']"

  echo "GNOME Terminal now uses $font with the One Dark colors. Open terminals update right away."
  echo "Note: GNOME Terminal does not draw ligatures or Monaspace texture healing."
}

# ---------------------------------------------------------------------------
# desktop: make Linux Mint Cinnamon look and feel closer to macOS
# ---------------------------------------------------------------------------

# autostart <name> <command>: starts the command when you log in.
autostart() {
  mkdir -p "$HOME/.config/autostart"
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nX-GNOME-Autostart-enabled=true\n' \
    "$1" "$2" >"$HOME/.config/autostart/$1.desktop"
}

# Prints the path of an app's .desktop file, for Plank launchers.
desktop_file() {
  local dir
  for dir in "$HOME/.local/share/applications" /usr/share/applications \
    "$HOME/.local/share/flatpak/exports/share/applications" /var/lib/flatpak/exports/share/applications; do
    [ -f "$dir/$1" ] && { echo "$dir/$1"; return 0; }
  done
  return 1
}

# Reads or changes one setting in a Cinnamon applet's JSON config.
#   applet_setting <file> <key>          prints the value
#   applet_setting <file> <key> <value>  sets it
applet_setting() {
  python3 -I - "$@" <<'EOF'
import json, sys
path, key = sys.argv[1], sys.argv[2]
data = json.load(open(path))
if len(sys.argv) > 3:
    data[key]["value"] = sys.argv[3]
    json.dump(data, open(path, "w"), indent=4)
else:
    value = data.get(key, {}).get("value")
    print(" ".join(value) if isinstance(value, list) else value or "")
EOF
}

setup_desktop() {
  if ! gsettings list-schemas 2>/dev/null | grep -qx org.cinnamon; then
    warn "This setup is for Linux Mint Cinnamon."
    return 1
  fi
  local spices="$HOME/.config/cinnamon/spices"
  local window_list menu
  window_list="$(ls "$spices"/grouped-window-list@cinnamon.org/*.json 2>/dev/null | head -1)"
  menu="$(ls "$spices"/menu@cinnamon.org/*.json 2>/dev/null | head -1)"

  # Save the current settings once, so the first run can always be undone
  local restore="$HOME/.config/dotfiles/desktop-restore.sh"
  if [ ! -f "$restore" ]; then
    mkdir -p "$(dirname "$restore")"
    local k
    {
      echo "# Undoes ./setup.sh desktop (settings from before its first run)"
      for k in "org.cinnamon.desktop.wm.preferences button-layout" "org.cinnamon panels-enabled" \
        "org.cinnamon panels-height" "org.cinnamon enabled-applets" "org.cinnamon hotcorner-layout" \
        "org.cinnamon.desktop.interface font-name" "org.cinnamon.desktop.wm.preferences titlebar-font" \
        "org.gnome.desktop.interface font-name" "org.cinnamon.desktop.interface gtk-theme" \
        "org.cinnamon.desktop.interface icon-theme" "org.cinnamon.desktop.interface cursor-theme" \
        "org.cinnamon.desktop.wm.preferences theme" "org.cinnamon.theme name"; do
        printf 'gsettings set %s %q\n' "$k" "$(gsettings get $k)"
      done
      if [ -n "$menu" ]; then
        cp "$menu" "$restore.menu.json"
        printf 'cp %q %q\n' "$restore.menu.json" "$menu"
      fi
      echo 'rm -f ~/.config/autostart/plank.desktop ~/.config/autostart/ulauncher.desktop'
      echo 'pkill -x plank; pkill -f bin/ulauncher'
    } >"$restore"
    echo "Saved your current settings. To undo everything: bash $restore"
  fi

  info "1. Window buttons in macOS order: close, minimize, maximize"
  gsettings set org.cinnamon.desktop.wm.preferences button-layout 'close,minimize,maximize:'

  info "2. Bar at the top, Plank dock at the bottom"
  # The apps pinned to the window list move to the dock
  local pinned=""
  [ -n "$window_list" ] && pinned="$(applet_setting "$window_list" pinned-apps)"
  gsettings set org.cinnamon panels-enabled "['1:0:top']"
  gsettings set org.cinnamon panels-height "['1:30']"
  # The dock shows the open windows, so the bar does not need a window list
  gsettings set org.cinnamon enabled-applets "$(gsettings get org.cinnamon enabled-applets | python3 -I -c '
import ast, sys
print([a for a in ast.literal_eval(sys.stdin.read()) if "window-list@" not in a])')"

  has plank || pkg_install - plank plank -
  if has plank; then
    local launchers="$HOME/.config/plank/dock1/launchers" items=() app file
    if [ ! -d "$launchers" ]; then
      mkdir -p "$launchers"
      for app in $pinned; do
        file="$(desktop_file "$app")" || continue
        printf '[PlankDockItemPreferences]\nLauncher=file://%s\n' "$file" >"$launchers/${app%.desktop}.dockitem"
        items+=("'${app%.desktop}.dockitem'")
      done
    fi
    local dock=net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/
    gsettings set $dock position bottom
    gsettings set $dock hide-mode intelligent # hides only when a window covers it
    gsettings set $dock zoom-enabled true
    gsettings set $dock icon-size 48
    if [ ${#items[@]} -gt 0 ]; then
      gsettings set $dock dock-items "[$(IFS=,; echo "${items[*]}")]"
    fi
    autostart plank plank
    pgrep -x plank >/dev/null || (setsid plank >/dev/null 2>&1 &)
  else
    warn "Plank is not in this distro's repositories; install it by hand"
  fi

  info "3. Top right corner shows all windows (like Mission Control)"
  gsettings set org.cinnamon hotcorner-layout "['expo:false:0', 'scale:true:0', 'scale:false:0', 'desktop:false:0']"

  info "4. Inter as the interface font"
  fc-list : family | grep -qx Inter || pkg_install - fonts-inter rsms-inter-fonts inter-font
  gsettings set org.cinnamon.desktop.interface font-name 'Inter 10'
  gsettings set org.cinnamon.desktop.wm.preferences titlebar-font 'Inter Semi-Bold 10'
  gsettings set org.gnome.desktop.interface font-name 'Inter 10' 2>/dev/null || true

  info "5. Ulauncher as Spotlight"
  if ! has ulauncher; then
    case $PKG in
      apt)
        local url tmp
        url="$(curl -fsSL https://api.github.com/repos/Ulauncher/Ulauncher/releases/latest |
          sed -n 's/.*"browser_download_url": *"\([^"]*_all\.deb\)".*/\1/p' | head -1)"
        [ -n "$url" ] || { warn "Could not find the Ulauncher .deb"; return 1; }
        tmp="$(mktemp -d)"
        curl -fsSL "$url" -o "$tmp/ulauncher.deb"
        sudo apt-get install -y "$tmp/ulauncher.deb"
        rm -rf "$tmp"
        ;;
      dnf) pkg_install - - ulauncher - ;;
      *) warn "Install Ulauncher by hand: https://ulauncher.io" ;;
    esac
  fi
  if has ulauncher; then
    # Toshy turns Cmd+Space into Ctrl+Esc on Cinnamon, so Ulauncher listens
    # there and the Mint menu goes back to the Super key.
    local settings="$HOME/.config/ulauncher/settings.json"
    mkdir -p "$(dirname "$settings")"
    python3 -I - "$settings" <<'EOF'
import json, os, sys
path = sys.argv[1]
data = json.load(open(path)) if os.path.exists(path) else {}
data["hotkey-show-app"] = "<Primary>Escape"
json.dump(data, open(path, "w"), indent=4)
EOF
    [ -n "$menu" ] && applet_setting "$menu" overlay-key 'Super_L::Super_R'
    autostart ulauncher 'ulauncher --hide-window'
    pkill -f bin/ulauncher || true # nothing to stop on the first run
    (setsid ulauncher --hide-window >/dev/null 2>&1 &)
    echo "Cmd+Space (Ctrl+Esc) opens Ulauncher; the Super key opens the Mint menu."
  fi

  info "6. WhiteSur theme (window, panel, icons and cursor in the macOS style)"
  local accent
  accent="$(read_default "Accent color (default=blue, purple, pink, red, orange, yellow, green, grey)" pink)"
  # Installed here first: when they are missing, WhiteSur's own installer
  # takes drastic steps (resetting the clock, wiping apt's lists, pacman -Syyu)
  pkg_install - "sassc libglib2.0-dev-bin libxml2-utils" "sassc glib2-devel libxml2" "sassc glib2 libxml2"
  local src="$HOME/.local/src" repo
  for repo in WhiteSur-gtk-theme WhiteSur-icon-theme WhiteSur-cursors; do
    if [ -d "$src/$repo/.git" ]; then
      git -C "$src/$repo" pull -q --ff-only
    else
      git clone -q --depth 1 "https://github.com/vinceliuice/$repo.git" "$src/$repo"
    fi
  done
  # Installs into ~/.themes and ~/.local/share/icons (no sudo)
  (cd "$src/WhiteSur-gtk-theme" && ./install.sh -c dark -t "$accent")
  (cd "$src/WhiteSur-icon-theme" && ./install.sh -t "$accent")
  (cd "$src/WhiteSur-cursors" && ./install.sh)

  local suffix=""
  [ "$accent" = default ] || suffix="-$accent"
  gsettings set org.cinnamon.desktop.interface gtk-theme "WhiteSur-Dark$suffix"
  gsettings set org.cinnamon.desktop.wm.preferences theme "WhiteSur-Dark$suffix"
  gsettings set org.cinnamon.theme name "WhiteSur-Dark$suffix"
  gsettings set org.cinnamon.desktop.interface icon-theme "WhiteSur$suffix-dark"
  gsettings set org.cinnamon.desktop.interface cursor-theme WhiteSur-cursors
  # WhiteSur also has a Plank theme; Plank looks for themes in its own folder
  if [ -d "$HOME/.themes/WhiteSur-Dark$suffix/plank" ] && has plank; then
    mkdir -p "$HOME/.local/share/plank/themes"
    ln -sfn "$HOME/.themes/WhiteSur-Dark$suffix/plank" "$HOME/.local/share/plank/themes/WhiteSur-Dark$suffix"
    gsettings set net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/ theme "WhiteSur-Dark$suffix"
  fi
  echo "Some apps pick up the new theme and cursor only after logging out and back in."
}

# ---------------------------------------------------------------------------
# custom: scaffold a customization in local/<name>/ (never pushed)
# ---------------------------------------------------------------------------

# A customization holds company/machine-only config. .zshrc applies it when
# `detect` succeeds: bin/ on PATH, every *.sh sourced last. start.sh runs its
# install.sh. leak-patterns feeds the pre-commit hook. It gets its own local git
# repo (no remote) so it is versioned without going near GitHub.
setup_custom() {
  local name="${CUSTOM_NAME:-}"
  [ -n "$name" ] || name="$(read_default "Customization name (e.g. work)" "")"
  if ! [[ "$name" =~ ^[A-Za-z0-9_-]+$ ]]; then
    warn "Use only letters, numbers, - and _ in the name."
    return 1
  fi

  local dir="$DOTFILES/local/$name"
  if [ -e "$dir" ]; then
    warn "$dir already exists"
    return 1
  fi
  mkdir -p "$dir/bin"

  cat >"$dir/detect" <<'EOF'
# Exit 0 when this customization applies to the current machine; delete this
# file to always apply it. Runs with sh on every new shell, so keep it fast.
# Examples:
#   [ -d "$HOME/dev/acme" ]
#   [ "$(hostname -s)" = my-work-laptop ]
#   [ "$(git config --global user.email)" != "${USER}@personal.example" ]
exit 0
EOF

  cat >"$dir/$name.sh" <<EOF
# Sourced (zsh) at the end of ~/dotfiles/.zshrc when ./detect passes, so it can
# override the generic config. Every *.sh in this folder is sourced.
# Executables in ./bin are already on PATH.

# export SOME_VAR=value
# alias work-repo='cd ~/dev/acme'
EOF

  cat >"$dir/install.sh" <<'EOF'
#!/usr/bin/env bash
# Optional: run by ./start.sh (from this folder) when ./detect passes.
# Install tools, clone repos, etc. Must be safe to run again. Delete if unused.
EOF

  cat >"$dir/leak-patterns" <<EOF
# Extended regexes (case-insensitive), one per line. The dotfiles pre-commit hook
# refuses to commit any added line, or commit author, matching one of them.
$name
EOF

  touch "$dir/bin/.gitkeep"

  if has git; then
    git -C "$dir" init -q
    git -C "$dir" add -A
    git -C "$dir" -c commit.gpgsign=false commit -q -m "Scaffold $name customization" ||
      warn "Could not commit; the repo was still created in $dir"
  fi

  info "Created $dir"
  echo "  1. Edit detect, $name.sh and leak-patterns (add bin/ scripts, install.sh if needed)"
  echo "  2. Open a new terminal (or run: refresh) to apply it"
  echo "  It has its own local git repo; nothing in local/ is ever pushed with the dotfiles."
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

SETUPS=(
  "git|Git identity and GPG commit signing"
  "terminal|GNOME Terminal font (Monaspace Neon by default) and One Dark colors"
  "desktop|macOS look for Cinnamon: buttons, top bar + Plank dock, hot corner, Inter, Ulauncher, WhiteSur"
  "custom|Company/machine-only config in local/<name>/, never pushed (./setup.sh custom <name>)"
)

usage() {
  echo "Usage: ./setup.sh <name>..."
  echo
  for entry in "${SETUPS[@]}"; do
    printf '  %-10s %s\n' "${entry%%|*}" "${entry#*|}"
  done
}

if [ $# -eq 0 ] || [ "$1" = -h ] || [ "$1" = --help ]; then
  usage
  exit 0
fi

# `custom` takes the customization name as its argument
if [ "$1" = custom ]; then
  CUSTOM_NAME="${2:-}"
  set -- custom
fi

for name in "$@"; do
  if ! declare -F "setup_$name" >/dev/null; then
    warn "Unknown setup: $name"
    usage
    exit 1
  fi
done

failed=()
for name in "$@"; do
  info "Setting up $name"
  (set -e; "setup_$name")
  [ $? -eq 0 ] || { warn "$name failed"; failed+=("$name"); }
done

if [ ${#failed[@]} -gt 0 ]; then
  warn "These did not finish: ${failed[*]}"
  exit 1
fi
info "Done!"
