# Dotfiles

## Getting Started:

```sh
cd ~
git clone https://github.com/joaomarcuslf/dotfiles/

cd dotfiles

sudo chmod +x start.sh
./start.sh      # asks before each optional tool
./start.sh -y   # installs everything without asking
./start.sh ruby # only installs the named tools (node, ruby, python, clojure)
```

Works on macOS (Homebrew) and Linux (apt, dnf or pacman), and it is safe to run again. Optional tools: Node (nvm), Ruby (rvm), Python (Miniconda) and Clojure (Java + Clojure CLI, optionally Leiningen).

To add a tool, write an `install_<name>` function in `start.sh` and add it to the `OPTIONAL_TOOLS` list.

## Setup (after installing):

```sh
./setup.sh git   # git name/e-mail + GPG signed commits; copies the key and opens GitHub to paste it
```

Run `./setup.sh` with no arguments to list what it can set up. Shared helpers for both scripts live in `scripts/common.sh`.

## To manually install:
- [FiraCode](https://github.com/tonsky/FiraCode/wiki/Installing)
- [git-extras](https://github.com/tj/git-extras/blob/master/Installation.md)
- [Hyper](https://hyper.is/)
- [Docker](https://www.docker.com/)
- [Gitkraken](https://www.gitkraken.com/)
- [VsCode](https://code.visualstudio.com/)

## Recommended:
- [pip](https://pip.pypa.io/en/stable/installing/)
- [tig](https://jonas.github.io/tig/INSTALL.html)
- [Insomnia](https://insomnia.rest/download)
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

Also, after you run `start.sh`, your old configs will be saved in files with the sufix `.pre-dotfiles`.
