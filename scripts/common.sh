# Shared helpers for start.sh and setup.sh. Meant to be sourced, not run.
#
# Provides: info, warn, has, ask, pkg_install, open_url, copy_to_clipboard
# and the variables OS, ARCH and PKG.

: "${ASSUME_YES:=0}"

info() { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
has() { command -v "$1" >/dev/null 2>&1; }

ask() {
  [ "$ASSUME_YES" = 1 ] && return 0
  local yn
  while true; do
    read -r -p "Do you wish to install $1? (y/n) " yn
    case $yn in
      [Yy]*) return 0 ;;
      [Nn]*) return 1 ;;
      *) echo "Please answer yes or no." ;;
    esac
  done
}

OS="$(uname -s)"   # Darwin | Linux
ARCH="$(uname -m)" # x86_64 | arm64 | aarch64

if [ "$OS" = "Darwin" ]; then
  PKG=brew
elif has apt-get; then
  PKG=apt
elif has dnf; then
  PKG=dnf
elif has pacman; then
  PKG=pacman
else
  warn "Unsupported system: no brew, apt, dnf or pacman found."
  exit 1
fi

# pkg_install <brew names> <apt names> <dnf names> <pacman names>
# Pass "-" to skip a package manager.
pkg_install() {
  local names
  case $PKG in
    brew) names=$1 ;;
    apt) names=$2 ;;
    dnf) names=$3 ;;
    pacman) names=$4 ;;
  esac
  [ "$names" = "-" ] && return 0
  case $PKG in
    brew) brew install $names ;;
    apt) sudo apt-get install -y $names ;;
    dnf) sudo dnf install -y $names ;;
    pacman) sudo pacman -S --needed --noconfirm $names ;;
  esac
}

# Open a URL in the default browser.
open_url() {
  if [ "$OS" = Darwin ]; then
    open "$1"
  elif has xdg-open; then
    xdg-open "$1" >/dev/null 2>&1 &
  else
    return 1
  fi
}

# Copy stdin to the clipboard, installing a clipboard tool if needed.
copy_to_clipboard() {
  if [ "$OS" = Darwin ]; then
    pbcopy
    return
  fi
  if [ "${XDG_SESSION_TYPE:-}" = wayland ]; then
    has wl-copy || pkg_install - wl-clipboard wl-clipboard wl-clipboard >&2
    wl-copy
  else
    has xclip || pkg_install - xclip xclip xclip >&2
    xclip -selection clipboard
  fi
}
