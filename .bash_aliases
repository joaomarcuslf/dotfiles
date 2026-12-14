alias bat='upower -i /org/freedesktop/UPower/devices/battery_BAT0| grep -E "state|to\ full|percentage"'
alias dot='cd ~/dotfiles'
alias findInFiles='grep -Rins'
alias mkdir='mkdir -p'
alias ports='lsof -i -n -P | grep TCP'
alias refresh='source ~/.zshrc'
alias reload='refresh'
alias rm='rm -i -f'
alias wor='cd ~/workspace'
alias google='googler -n 7 -c ru -l ru'

# Git
alias add='git add'
alias addAll='add -A'
alias commit='git commit'
alias ammend='commit --ammend'
alias checkout='git checkout'
alias rebase='git rebase'
alias master='checkout master'
alias merge='git merge'
alias clone='git clone'
alias pull='git pull --prune --tags --rebase'
alias push='git push'
alias pushBranch='push origin HEAD'
alias status='git status'
alias git-status='git status -sb'
alias stash='git stash'
alias wip='commit -am "WIP"'
alias git-wipe='git branch --merged >/tmp/merged-branches && vim /tmp/merged-branches && xargs git branch -d </tmp/merged-branches'

# Node
alias nc='rm -rf node_modules && ni'
alias ni='npm install'
alias nr='npm run'
alias nt='npm test'
alias npm-clear='nc'
alias npm-install='ni'
alias npm-run='nr'
alias npm-test='nt'
alias y='yarn'
alias ya='yarn add'
alias yt='yarn test'
alias yd='yarn dev'
alias yc='rm -rf node_modules && y'
alias yarn-add='ya'
alias yarn-test='yt'
alias yarn-clear='yc'
alias yarn-crisis='rm -rf node_modules && rm yarn.lock && y'

# Ruby
alias bexec='bundle exec'
alias binstall='bundle install'
alias bupdate='bundle update'
alias railss='bundle exec rails s'
alias rmigrate='bundle exec rake db:migrate'
alias rscaffold='bundle exec rails generate scaffold'

# Go

alias got="go get"
alias got-all="go get ./..."

# Personal Scripts
alias remove-duplicates='python3 ~/dotfiles/scripts/remove-duplicates.py'
alias branch='python3 ~/dotfiles/scripts/git-branch.py'

# New aliases
alias git-profile='node ~/dotfiles/scripts/git-profile.js'
alias ti='tig'
alias lg='lazygit'
alias test-factory='bash <(curl -s https://raw.githubusercontent.com/arctouch/web-tests-factory/main/testsFactory.sh)'

# Editors
alias n='nvim'
alias nv='nvim'
alias v='vim'
alias vim='nvim'

# Claude Code
alias c='claude --model "sonnet[1m]"'
alias yolo-c='claude --dangerously-skip-permissions --model "sonnet[1m]"'

# Git workflows
# Updates the default branch (main, master, ...) and merges it into the current
# one, stashing uncommitted work around it.
sync-main() {
  local STASHED=0 default_branch rc=0
  default_branch=$(git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
  if [ -z "$default_branch" ]; then
    if git show-ref --verify --quiet refs/remotes/origin/main; then
      default_branch=main
    elif git show-ref --verify --quiet refs/remotes/origin/master; then
      default_branch=master
    else
      echo "sync-main: could not determine default branch (no origin/main or origin/master)" >&2
      return 1
    fi
  fi

  if [ -n "$(git status --porcelain)" ]; then
    git stash -u && STASHED=1
  fi

  git checkout "$default_branch" && git pull && git switch - && git merge "$default_branch"
  rc=$?

  [ "$STASHED" -eq 1 ] && git stash pop
  return $rc
}
alias ci-push='commit -m "Empty commit" --allow-empty && push'
