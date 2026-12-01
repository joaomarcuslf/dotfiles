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

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

OPTIONAL_TOOLS=(
  "node|NVM and Node"
  "ruby|RVM and Ruby"
  "python|Miniconda and Python"
  "clojure|Java and Clojure"
)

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
