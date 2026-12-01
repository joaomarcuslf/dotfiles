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
# Run
# ---------------------------------------------------------------------------

SETUPS=(
  "git|Git identity and GPG commit signing"
  "terminal|GNOME Terminal font (Monaspace Neon by default) and One Dark colors"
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
