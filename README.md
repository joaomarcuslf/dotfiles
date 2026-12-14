# Dotfiles

## Getting Started:

```sh
cd ~
git clone https://github.com/joaomarcuslf/dotfiles/

cd dotfiles

sudo chmod +x start.sh
./start.sh      # asks before each optional tool
./start.sh -y   # installs everything without asking
./start.sh ruby # only installs the named tools (node, ruby, python, clojure, firacode, monaspace, git-extras, tig, lazygit, insomnia, docker, toshy)
```

Works on macOS (Homebrew) and Linux (apt, dnf or pacman), and it is safe to run again. Optional tools: Node (nvm), Ruby (rvm), Python (Miniconda), Clojure (Java + Clojure CLI, optionally Leiningen), the FiraCode and [Monaspace](https://github.com/githubnext/monaspace) fonts, [git-extras](https://github.com/tj/git-extras), [tig](https://jonas.github.io/tig/), [lazygit](https://github.com/jesseduffield/lazygit), [Insomnia](https://insomnia.rest/), [Docker](https://www.docker.com/) and, on Linux only, [Toshy](https://github.com/RedBearAK/toshy) for Mac-style keyboard shortcuts (uninstall with `~/.local/src/toshy/setup_toshy.py uninstall`).

To add a tool, write an `install_<name>` function in `start.sh` and add it to the `OPTIONAL_TOOLS` list.

## Setup (after installing):

```sh
./setup.sh git   # git name/e-mail + GPG signed commits; copies the key and opens GitHub to paste it
./setup.sh terminal   # GNOME Terminal font (Monaspace Neon by default) and One Dark colors
./setup.sh desktop    # Linux Mint Cinnamon closer to macOS: button order, top bar + Plank dock, hot corner, Inter font, Ulauncher on Cmd+Space, WhiteSur theme
./setup.sh custom work   # scaffolds a company/machine-only customization in local/work/ (see below)
```

`setup.sh desktop` saves your previous settings the first time it runs; undo with `bash ~/.config/dotfiles/desktop-restore.sh`.

Run `./setup.sh` with no arguments to list what it can set up. Shared helpers for both scripts live in `scripts/common.sh`.

## To manually install:
- [Hyper](https://hyper.is/)
- [Gitkraken](https://www.gitkraken.com/)
- [VsCode](https://code.visualstudio.com/)

## Recommended:
- [pip](https://pip.pypa.io/en/stable/installing/)
- [RStudio](https://rstudio.com/products/rstudio/download/)
- [R](https://cran.r-project.org/)
- [Anaconda](https://docs.anaconda.com/anaconda/install/)

<!-- Commenting this out, giving Hyper a chance
## Mac only:

- iterm2
- [One Dark](https://github.com/one-dark/iterm-one-dark-theme)
- [brew](https://brew.sh/index_pt-br.html)

## Linux only:

- terminator
- [One Dark](https://github.com/EliverLara/terminator-themes) -->

## How to use this repo:

This is my dotfiles, it comes with a bunch of scripts, and configs to improve my productive. If you want to use, you must follow the [Getting started](#getting-started), and then [manually install](#to-manually-install) some packages that are useful.

If you need to add custom variables, create this files `~/.bash_locals`, this will be imported in the `.bashrc` keeping your exports safe.

## Customizations (company/machine-only config, never pushed)

Anything tied to one employer or machine (work aliases, work scripts, env overrides) goes in a **customization**: a folder in `~/dotfiles/local/`. `local/` is gitignored, so none of it ever reaches GitHub. Create one with:

```sh
./setup.sh custom work
```

That scaffolds `local/work/` with its own local git repo (no remote):

```
local/work/
├── detect          # sh condition: exit 0 when this machine should get it (delete to always apply)
├── work.sh         # every *.sh is sourced at the END of .zshrc, so it can override the generic config
├── bin/            # executables here are put on PATH
├── install.sh      # optional: run by ./start.sh (install tools, clone repos...); must be re-runnable
└── leak-patterns   # regexes the pre-commit hook refuses to commit (one per line)
```

It is applied automatically: every new shell runs each customization's `detect` and, when it passes, adds `bin/` to PATH and sources its `*.sh`; `./start.sh` also runs its `install.sh`. To bring a customization to another machine, copy (or clone, from wherever you keep it) the folder into `local/` and open a new terminal.

`start.sh` sets `core.hooksPath` to `scripts/hooks`. Its `pre-commit` blocks any staged line, and any commit author, matching a `local/*/leak-patterns` regex (bypass once with `git commit --no-verify`). If your global git e-mail is a work one, set a personal one for this repo: `git config --local user.email <email>`.

If `~/.zshrc` is managed by someone else (e.g. a work laptop), keep it and add `source ~/dotfiles/.zshrc` to it instead of symlinking; the auto-update and `local/` loading still find the repo.

Also, after you run `start.sh`, your old configs will be saved in files with the sufix `.pre-dotfiles`.
