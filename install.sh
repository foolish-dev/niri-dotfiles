#!/usr/bin/env sh
# Thanatos Linux installer.
#
# Distils foolish-dev/thanatos-linux onto an Arch/CachyOS base: the niri
# scrolling-tile session, the Noctalia shell, grogu wallpaper-driven theming,
# teleia, the BlackArch tool set and the rest -- installed and deployed by the
# `dotctl` binary, which also brands the system "Thanatos Linux".
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/foolish-dev/thanatos-linux/main/install.sh | sh
#
# Overrides (env):
#   DOTFILES_DIR=$HOME/thanatos-linux   # where to clone
#   BRANCH=main                        # branch/tag to install
#   AUTO_INSTALL=1                     # install a missing Rust toolchain without asking
#   NO_AUTO_INSTALL=1                  # never auto-install; fail with instructions
set -eu

REPO="https://github.com/foolish-dev/thanatos-linux"
BRANCH="${BRANCH:-main}"
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/thanatos-linux}"

say() { printf '\033[1;35m::\033[0m %s\n' "$1"; }
die() { printf '\033[1;31mthanatos:\033[0m %s\n' "$1" >&2; exit 1; }

say "Thanatos Linux -- bootstrapping from $REPO ($BRANCH)"

[ "$(id -u)" != 0 ] || die "run this as your normal user, not root -- dotctl uses sudo only where it must."
command -v pacman >/dev/null 2>&1 || die "Thanatos Linux installs on an Arch/CachyOS base; no pacman here."
command -v git >/dev/null 2>&1 || die "git is required: sudo pacman -S --needed git, then re-run."

# A Rust toolchain (cargo) builds dotctl. Prefer an existing one; otherwise
# bootstrap rustup via pacman (the Arch way), with consent.
[ -d "$HOME/.cargo/bin" ] && PATH="$HOME/.cargo/bin:$PATH"
if ! command -v cargo >/dev/null 2>&1; then
    want=0
    if [ "${AUTO_INSTALL:-0}" = 1 ]; then
        want=1
    elif [ "${NO_AUTO_INSTALL:-0}" != 1 ] && [ -r /dev/tty ]; then
        printf 'Rust (cargo) is needed to build dotctl. Install rustup via pacman now? [Y/n] '
        ans=""
        read -r ans </dev/tty 2>/dev/null || ans=""
        case "$ans" in
            "" | y | Y | yes | YES) want=1 ;;
            *) want=0 ;;
        esac
    fi
    [ "$want" = 1 ] || die "cargo required. Install it (sudo pacman -S --needed rustup && rustup default stable) and re-run."
    say "installing the Rust toolchain (rustup) ..."
    sudo pacman -S --needed --noconfirm rustup || die "rustup install failed."
    rustup default stable >/dev/null 2>&1 || true
    [ -d "$HOME/.cargo/bin" ] && PATH="$HOME/.cargo/bin:$PATH"
    command -v cargo >/dev/null 2>&1 || die "cargo still not on PATH after installing rustup."
fi

# Clone (shallow) or update the dotfiles.
if [ -d "$DOTFILES_DIR/.git" ]; then
    say "updating $DOTFILES_DIR"
    git -C "$DOTFILES_DIR" pull --ff-only || die "update failed; resolve $DOTFILES_DIR by hand and re-run."
else
    say "cloning into $DOTFILES_DIR"
    git clone --depth 1 --branch "$BRANCH" "$REPO" "$DOTFILES_DIR" || die "clone failed."
fi

# Build dotctl, then let it do the rest: install every package the configs call,
# deploy the dotfiles, and brand the system "Thanatos Linux". This step is long
# and runs `sudo pacman`.
say "building dotctl"
cargo install --path "$DOTFILES_DIR" --locked || die "building dotctl failed."
[ -d "$HOME/.cargo/bin" ] && PATH="$HOME/.cargo/bin:$PATH"
command -v dotctl >/dev/null 2>&1 || die "dotctl built but not on PATH -- add ~/.cargo/bin to PATH and re-run 'dotctl all'."

say "running dotctl all -- installing packages and deploying the desktop"
dotctl all

say "Thanatos Linux is installed. Log out and choose the niri session (or reboot)."
