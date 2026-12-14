. ~/.bashrc

if [ -f ~/.bash_aliases ]; then
  . ~/.bash_aliases
fi

if [ -f ~/.bash_exports ]; then
  . ~/.bash_exports
fi

if [ -f ~/.bash_locals ]; then
  . ~/.bash_locals
fi

ENABLE_LOAD_NVM=1

# Keep the dotfiles up to date: find the repo from this file's own path (works
# whether ~/.zshrc is a symlink to it or a machine file that sources it) and
# fast-forward master when it is behind. Only on master with no local changes,
# so it never merges or touches work in progress. Changes load in the next shell.
DOTFILES_DIR="${${(%):-%x}:A:h}"
if [ -d "$DOTFILES_DIR/.git" ] &&
  [ "$(git -C "$DOTFILES_DIR" symbolic-ref --short -q HEAD)" = master ] &&
  [ -z "$(git -C "$DOTFILES_DIR" status --porcelain)" ]; then
  git -C "$DOTFILES_DIR" fetch -q 2>/dev/null
  if [ "$(git -C "$DOTFILES_DIR" rev-list --count master..master@{upstream} 2>/dev/null)" -gt 0 ] 2>/dev/null; then
    echo "Updating dotfiles, pulling from remote"
    git -C "$DOTFILES_DIR" pull -q --ff-only && echo "Dotfiles updated; open a new terminal to load them"
  fi
fi

export PATH=$HOME/bin:/usr/local/bin:$PATH
export ZSH=~/.oh-my-zsh

autoload -U add-zsh-hook

load-nvmrc() {
  if [ "$ENABLE_LOAD_NVM" -gt 0 ]; then
    if [[ -f .nvmrc && -r .nvmrc ]]; then
      nvm use
    fi
  fi
}

add-zsh-hook chpwd load-nvmrc

ENABLE_CORRECTION="true"

ZSH_THEME="joaomarcuslf"

plugins=(git git-extras zsh-autosuggestions alias-tips rvm python pip)

source $ZSH/oh-my-zsh.sh

export GOROOT=/usr/local/go
export GOPATH=$HOME/go
export PATH=$PATH:$GOROOT/bin

# Conda (installed by start.sh in ~/miniconda3; also finds other common locations)
for __conda_dir in "$HOME/miniconda3" "$HOME/miniforge3" "$HOME/miniconda" "$HOME/anaconda3" "$HOME/opt/anaconda3"; do
  if [ -x "$__conda_dir/bin/conda" ]; then
    eval "$("$__conda_dir/bin/conda" shell.zsh hook 2>/dev/null)"
    break
  fi
done
unset __conda_dir

export NVM_DIR="$([ -z "${XDG_CONFIG_HOME-}" ] && printf %s "${HOME}/.nvm" || printf %s "${XDG_CONFIG_HOME}/nvm")"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh" # This loads nvm
# Add RVM to PATH for scripting. Make sure this is the last PATH variable change.
export PATH="$PATH:$HOME/.rvm/bin"

# Customizations: each folder in $DOTFILES_DIR/local/ (gitignored, never pushed)
# is applied when its optional `detect` script succeeds: bin/ goes on PATH and
# every *.sh is sourced. Loaded last so it can override anything above.
# Create one with `./setup.sh custom <name>`; see README.
for __custom in "$DOTFILES_DIR"/local/*(N/); do
  [ -f "$__custom/detect" ] && ! sh "$__custom/detect" >/dev/null 2>&1 && continue
  [ -d "$__custom/bin" ] && export PATH="$__custom/bin:$PATH"
  for __custom_file in "$__custom"/*.sh(N); do
    . "$__custom_file"
  done
done
unset __custom __custom_file
