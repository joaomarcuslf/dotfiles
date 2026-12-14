#!/usr/bin/env bash
#
# Installs the tools I use and links the dotfiles from this repository.
# Works on macOS (Homebrew) and Linux (apt, dnf or pacman).
#
# Usage:
#   ./start.sh          # asks before each optional tool
#   ./start.sh -y       # installs everything without asking
#   ./start.sh ruby     # only (re)installs the named tools, skips the base setup
#
# Safe to run again: steps that are already done are skipped.
#
# To add a new tool: write an `install_<name>` function below and add
# "<name>|<Description>" to the OPTIONAL_TOOLS list at the bottom.

set -u

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSUME_YES=0
ONLY=()
for arg in "$@"; do
  case $arg in
    -y | --yes) ASSUME_YES=1 ;;
    *) ONLY+=("$arg") ;;
  esac
done

. "$DOTFILES/scripts/common.sh"

# Clone a git repo only if it is not there yet.
clone_once() {
  [ -d "$2" ] || git clone --depth 1 "$1" "$2"
}

# Back up an existing file once, then symlink it to the repository.
link() {
  local src="$DOTFILES/$1" dest="$HOME/$1"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    return 0
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    mv "$dest" "$dest.pre-dotfiles"
    echo "Saved old $1 as $1.pre-dotfiles"
  fi
  ln -s "$src" "$dest"
}

# ---------------------------------------------------------------------------
# Base: package manager, shell and dotfiles
# ---------------------------------------------------------------------------

install_base() {
  if [ "$PKG" = brew ]; then
    if ! has brew; then
      info "Installing Homebrew"
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
      # Apple Silicon installs to /opt/homebrew, Intel to /usr/local
      for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        [ -x "$b" ] && eval "$("$b" shellenv)" && break
      done
    fi
    brew update
  elif [ "$PKG" = apt ]; then
    sudo apt-get update
  fi

  info "Installing base packages"
  pkg_install "git curl wget zsh vim gnupg" \
    "git curl wget zsh vim gnupg build-essential" \
    "git curl wget zsh vim gnupg2 @development-tools" \
    "git curl wget zsh vim gnupg base-devel"
}

install_zsh() {
  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    info "Installing Oh My Zsh"
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
      sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
  fi

  info "Installing zsh theme and plugins"
  ln -sf "$DOTFILES/zsh-themes/joaomarcuslf.zsh-theme" "$HOME/.oh-my-zsh/themes/joaomarcuslf.zsh-theme"
  local plugins="$HOME/.oh-my-zsh/custom/plugins"
  clone_once https://github.com/djui/alias-tips.git "$plugins/alias-tips"
  clone_once https://github.com/zsh-users/zsh-autosuggestions "$plugins/zsh-autosuggestions"

  if [ "$(basename "${SHELL:-}")" != zsh ]; then
    info "Setting zsh as the default shell"
    chsh -s "$(command -v zsh)" || warn "Could not change the shell; run: chsh -s $(command -v zsh)"
  fi
}

install_dotfiles() {
  info "Linking dotfiles (old ones are saved with the .pre-dotfiles suffix)"
  for f in .vimrc .zshrc .bash_aliases .bash_exports .bashrc .hyper.js; do
    link "$f"
  done
  touch "$HOME/.bash_locals"
  mkdir -p "$DOTFILES/local"
  # Blocks commits matching any local/<custom>/leak-patterns (see README)
  git -C "$DOTFILES" config core.hooksPath scripts/hooks
  install_customizations
}

# Customizations live in local/<name>/ (gitignored, never pushed). Each one
# whose optional `detect` script succeeds gets its optional `install.sh` run.
# The shell part (bin/ on PATH, *.sh sourced) is applied by .zshrc.
install_customizations() {
  local dir name found=0
  for dir in "$DOTFILES"/local/*/; do
    [ -d "$dir" ] || continue
    found=1
    name="$(basename "$dir")"
    if [ -f "$dir/detect" ] && ! sh "$dir/detect" >/dev/null 2>&1; then
      info "Customization '$name': not for this machine (detect failed), skipping"
      continue
    fi
    info "Customization '$name': applying"
    if [ -f "$dir/install.sh" ]; then
      (cd "$dir" && bash ./install.sh) || warn "Customization '$name': install.sh failed"
    fi
  done
  if [ $found -eq 0 ]; then
    info "No customizations in local/. To add company/machine-only config: ./setup.sh custom <name>"
  fi
}

# ---------------------------------------------------------------------------
# Optional tools
# ---------------------------------------------------------------------------

install_node() {
  export NVM_DIR="$HOME/.nvm"
  if [ ! -s "$NVM_DIR/nvm.sh" ]; then
    local version
    version="$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest |
      sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')"
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${version:-master}/install.sh" | PROFILE=/dev/null bash
  fi
  . "$NVM_DIR/nvm.sh"
  nvm install --lts
  nvm alias default 'lts/*'
}

install_ruby() {
  if [ ! -s "$HOME/.rvm/scripts/rvm" ]; then
    # RVM verifies its download with these keys
    curl -sSL https://rvm.io/mpapis.asc | gpg --import -
    curl -sSL https://rvm.io/pkuczynski.asc | gpg --import -
    curl -sSL https://get.rvm.io | bash -s stable --ignore-dotfiles
  fi
  # On Linux, install Ruby's build dependencies here instead of letting RVM do
  # it: RVM runs `apt-get update` (fails on any broken third-party repo) and
  # does not recognise every distro (e.g. Linux Mint).
  local autolibs=enable
  if [ "$PKG" != brew ]; then
    pkg_install - \
      "build-essential autoconf bison libssl-dev libyaml-dev libreadline-dev zlib1g-dev libffi-dev libgmp-dev libncurses-dev" \
      "autoconf bison openssl-devel libyaml-devel readline-devel zlib-devel libffi-devel gmp-devel ncurses-devel" \
      "base-devel autoconf bison openssl libyaml readline zlib libffi gmp ncurses"
    autolibs=disable
  fi

  # RVM's own scripts break under `set -u` / `set -e`, so turn them off here
  # and chain the steps with && so a failure is still reported.
  set +eu
  . "$HOME/.rvm/scripts/rvm" &&
    rvm get master && # the "stable" release is from 2021 and only knows old Rubies
    rvm autolibs "$autolibs" &&
    rvm install ruby --default &&
    gem install bundler
}

install_python() {
  local dir="$HOME/miniconda3"
  if [ ! -x "$dir/bin/conda" ]; then
    local os arch
    [ "$OS" = Darwin ] && os=MacOSX || os=Linux
    case $ARCH in
      arm64 | aarch64) [ "$OS" = Darwin ] && arch=arm64 || arch=aarch64 ;;
      *) arch=x86_64 ;;
    esac
    curl -fsSL "https://repo.anaconda.com/miniconda/Miniconda3-latest-$os-$arch.sh" -o /tmp/miniconda.sh
    bash /tmp/miniconda.sh -b -p "$dir"
    rm -f /tmp/miniconda.sh
  fi
  # No `conda init`: it would write into ~/.zshrc, which is this repo.
  # .zshrc already loads conda from ~/miniconda3.
}

install_java() {
  if has java && java -version >/dev/null 2>&1; then
    return 0
  fi
  info "Installing Java (needed by Clojure)"
  if [ "$PKG" = brew ]; then
    brew install --cask temurin
  else
    pkg_install - default-jdk java-latest-openjdk-devel jdk-openjdk
  fi
}

install_clojure() {
  install_java
  if [ "$PKG" = brew ]; then
    brew install clojure/tools/clojure
  else
    pkg_install - "rlwrap" "rlwrap" "rlwrap"
    local tmp
    tmp="$(mktemp -d)"
    curl -fsSL https://github.com/clojure/brew-install/releases/latest/download/linux-install.sh -o "$tmp/linux-install.sh"
    sudo bash "$tmp/linux-install.sh"
    rm -rf "$tmp"
  fi

  if ask "Leiningen (Clojure build tool)"; then
    if [ "$PKG" = brew ]; then
      brew install leiningen
    else
      mkdir -p "$HOME/bin"
      curl -fsSL https://raw.githubusercontent.com/technomancy/leiningen/stable/bin/lein -o "$HOME/bin/lein"
      chmod +x "$HOME/bin/lein"
      "$HOME/bin/lein" version
    fi
  fi
}

install_firacode() {
  if [ "$PKG" = brew ]; then
    brew install --cask font-fira-code
  else
    pkg_install - fonts-firacode fira-code-fonts ttf-fira-code
  fi
}

install_monaspace() {
  if [ "$PKG" = brew ]; then
    brew install --cask font-monaspace
    return
  fi
  fc-list | grep -qi "Monaspace Neon" && return 0
  # Not packaged by the distros, so use the GitHub release (static .otf files)
  local version tmp dir="$HOME/.local/share/fonts/monaspace"
  version="$(curl -fsSL https://api.github.com/repos/githubnext/monaspace/releases/latest |
    sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')"
  [ -n "$version" ] || { warn "Could not find the latest Monaspace version"; return 1; }
  has unzip || pkg_install - unzip unzip unzip
  tmp="$(mktemp -d)"
  curl -fsSL "https://github.com/githubnext/monaspace/releases/download/$version/monaspace-static-$version.zip" -o "$tmp/monaspace.zip"
  mkdir -p "$dir"
  unzip -j -o -q "$tmp/monaspace.zip" '*.otf' -d "$dir"
  rm -rf "$tmp"
  fc-cache -f "$dir"
}

# Mac-style keyboard shortcuts on Linux (https://github.com/RedBearAK/toshy).
# Its installer asks its own questions and runs sudo itself.
install_toshy() {
  if [ "$OS" != Linux ]; then
    warn "Toshy is only for Linux; macOS already has these shortcuts"
    return 0
  fi
  if [ -d "$HOME/.config/toshy" ]; then
    echo "Toshy is already installed"
    return 0
  fi
  # Kept around: uninstalling runs from this folder (./setup_toshy.py uninstall)
  local src="$HOME/.local/src/toshy"
  clone_once https://github.com/RedBearAK/toshy.git "$src"
  (cd "$src" && ./setup_toshy.py install)
  warn "Log out and back in (or reboot) if the Toshy tray icon does not show up"
}

install_git-extras() {
  pkg_install git-extras git-extras git-extras git-extras
}

install_tig() {
  pkg_install tig tig tig tig
}

install_lazygit() {
  if has lazygit; then
    return 0
  fi
  case $PKG in
    brew) brew install lazygit; return ;;
    pacman) pkg_install - - - lazygit; return ;;
  esac
  # apt and dnf do not ship lazygit everywhere, so use the GitHub release
  local version arch tmp
  version="$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest |
    sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')"
  [ -n "$version" ] || { warn "Could not find the latest lazygit version"; return 1; }
  case $ARCH in
    arm64 | aarch64) arch=arm64 ;;
    *) arch=x86_64 ;;
  esac
  tmp="$(mktemp -d)"
  curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${version}/lazygit_${version}_Linux_${arch}.tar.gz" |
    tar -xz -C "$tmp" lazygit
  sudo install "$tmp/lazygit" /usr/local/bin/lazygit
  rm -rf "$tmp"
}

install_insomnia() {
  if [ "$PKG" = brew ]; then
    brew install --cask insomnia
    return
  fi
  if [ "$PKG" = apt ] && [ "$ARCH" = x86_64 ]; then
    has insomnia && return 0
    local url tmp
    url="$(curl -fsSL https://api.github.com/repos/Kong/insomnia/releases/latest |
      sed -n 's/.*"browser_download_url": *"\([^"]*Insomnia\.Core-[^"]*\.deb\)".*/\1/p')"
    [ -n "$url" ] || { warn "Could not find the Insomnia .deb"; return 1; }
    tmp="$(mktemp -d)"
    curl -fsSL "$url" -o "$tmp/insomnia.deb"
    sudo apt-get install -y "$tmp/insomnia.deb"
    rm -rf "$tmp"
    return
  fi
  # Other distros: Insomnia only ships a .deb, so use Flathub
  has flatpak || pkg_install - flatpak flatpak flatpak
  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  flatpak install --user -y flathub rest.insomnia.Insomnia
}

install_docker() {
  if [ "$PKG" = brew ]; then
    brew install --cask docker
    return
  fi
  if ! has docker; then
    case $PKG in
      apt)
        # Docker's own repo (the distro's docker.io is often old). Ubuntu-based
        # distros like Linux Mint use the Ubuntu repo of their base release.
        local distro codename
        distro="$(. /etc/os-release && [ -n "${UBUNTU_CODENAME:-}" ] && echo ubuntu || echo debian)"
        codename="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
        sudo install -m 0755 -d /etc/apt/keyrings
        sudo curl -fsSL "https://download.docker.com/linux/$distro/gpg" -o /etc/apt/keyrings/docker.asc
        sudo chmod a+r /etc/apt/keyrings/docker.asc
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$distro $codename stable" |
          sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
        # Refresh only Docker's repo, so a broken third-party repo does not stop us
        sudo apt-get update -o Dir::Etc::sourcelist=sources.list.d/docker.list \
          -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0
        sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
        ;;
      dnf) pkg_install - - "moby-engine docker-compose" - ;;
      pacman) pkg_install - - - "docker docker-compose docker-buildx" ;;
    esac
  fi
  sudo systemctl enable --now docker
  # Run docker without sudo (takes effect after logging out and back in)
  if ! id -nG "$USER" | grep -qw docker; then
    sudo usermod -aG docker "$USER"
    warn "Log out and back in to use docker without sudo"
  fi
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

OPTIONAL_TOOLS=(
  "node|NVM and Node"
  "ruby|RVM and Ruby"
  "python|Miniconda and Python"
  "clojure|Java and Clojure"
  "firacode|FiraCode font"
  "monaspace|Monaspace font"
  "git-extras|git-extras"
  "tig|tig"
  "lazygit|lazygit"
  "insomnia|Insomnia"
  "docker|Docker"
)
[ "$OS" = Linux ] && OPTIONAL_TOOLS+=("toshy|Toshy (Mac-style keyboard shortcuts)")

info "Detected $OS ($ARCH), using $PKG"

if [ ${#ONLY[@]} -gt 0 ]; then
  # Named tools: install them directly, no questions
  ASSUME_YES=1
  for name in "${ONLY[@]}"; do
    declare -F "install_$name" >/dev/null || { warn "Unknown tool: $name"; exit 1; }
  done
else
  install_base
  install_zsh
  install_dotfiles
fi

failed=()
for entry in "${OPTIONAL_TOOLS[@]}"; do
  name="${entry%%|*}"
  label="${entry#*|}"
  if [ ${#ONLY[@]} -gt 0 ] && [[ " ${ONLY[*]} " != *" $name "* ]]; then
    continue
  fi
  echo
  if ask "$label"; then
    info "Installing $label"
    # Subshell so a failing tool does not stop the others
    # (set -e is ignored on the left side of ||, so check $? separately)
    (set -e; "install_$name")
    [ $? -eq 0 ] || { warn "$label failed"; failed+=("$label"); }
  fi
done

echo
if [ ${#failed[@]} -gt 0 ]; then
  warn "These did not install: ${failed[*]}"
else
  info "All done! Open a new terminal to load everything."
fi
