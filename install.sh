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
#   KERNEL=linux-zen                   # install this kernel + headers and wire the
#                                      # boot menu (default: keep the running kernel)
#   BASE=cachyos                       # set the Arch-based base dotctl targets:
#                                      # arch | cachyos | derivative (default: detect).
#                                      # cachyos adds the [cachyos] repo if missing.
#   SESSIONS=niri                      # session to install: niri | hyprland | plasma
#                                      # (a comma list installs several; default: all).
set -eu

REPO="https://github.com/foolish-dev/thanatos-linux"
BRANCH="${BRANCH:-main}"
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/thanatos-linux}"

say() { printf '\033[1;35m::\033[0m %s\n' "$1"; }
die() { printf '\033[1;31mthanatos:\033[0m %s\n' "$1" >&2; exit 1; }

# Everything runs inside main(), invoked on the very last line, so that a
# truncated `curl -fsSL ... | sh` (a dropped connection mid-download) fails
# to parse rather than executing a partial prefix -- which, since the body
# runs `sudo pacman`, could otherwise leave the system half-configured.
main() {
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

    # The os-release ID, read once and shared by the two prompts below.
    _id=""
    if [ -r /etc/os-release ]; then
        _line="$(grep -m1 '^ID=' /etc/os-release 2>/dev/null || true)"
        _id="${_line#ID=}"
        _id="${_id%\"}"
        _id="${_id#\"}"
    fi

    # Optional base pick, asked up front. Default keeps dotctl's own detection.
    # Choosing CachyOS on a stock Arch box makes dotctl add the [cachyos] repo;
    # choosing Arch forces the stock-Arch path (chaotic-aur for the AUR helper).
    # BASE=<arch|cachyos|derivative> (or DOTCTL_DISTRO=) selects non-interactively.
    base="${BASE:-${DOTCTL_DISTRO:-}}"
    if [ -z "$base" ] && [ "${NO_AUTO_INSTALL:-0}" != 1 ] && [ -r /dev/tty ]; then
        printf '\nSelect the Arch-based base to set up (detected: %s):\n' "${_id:-unknown}"
        printf '  1) keep detected   (default)\n'
        printf '  2) Arch            stock Arch + chaotic-aur for the AUR helper\n'
        printf '  3) CachyOS         CachyOS repos (added if missing) + its kernels\n'
        printf '  4) derivative      EndeavourOS/Garuda/Artix/... (treated as Arch)\n'
        printf 'Choice [1]: '
        bans=""
        read -r bans </dev/tty 2>/dev/null || bans=""
        case "$bans" in
            2) base=arch ;;
            3) base=cachyos ;;
            4) base=derivative ;;
            *) base="" ;;
        esac
    fi
    # dotctl reads the base from DOTCTL_DISTRO; export it so `dotctl kernel` and
    # `dotctl all` below both honour the pick.
    if [ -n "$base" ]; then
        export DOTCTL_DISTRO="$base"
        say "base: $base (dotctl will configure its repos)"
    fi

    # Optional session pick, asked up front: choose one of niri / Hyprland /
    # KDE Plasma. The shared base (Noctalia, grogu, fuzzel, the configs) installs
    # either way. SESSIONS=<name> selects non-interactively (a comma list still
    # works for more than one). Exported as DOTCTL_SESSIONS, which dotctl reads
    # and remembers, so a later `dotctl all` keeps the same pick; leaving it
    # empty reuses that saved pick, or installs all three if none was saved.
    sessions="${SESSIONS:-}"
    if [ -z "$sessions" ] && [ "${NO_AUTO_INSTALL:-0}" != 1 ] && [ -r /dev/tty ]; then
        # Default to the pick dotctl saved last time, so re-running the installer
        # and pressing Enter keeps your current session instead of reverting to
        # niri. First install (nothing saved) defaults to niri.
        statefile="${XDG_STATE_HOME:-$HOME/.local/state}/dotctl/sessions"
        saved=""
        [ -r "$statefile" ] && saved="$(cat "$statefile" 2>/dev/null)"
        def="${saved:-niri}"
        printf '\nSelect your session:\n'
        printf '  1) niri         scrolling tiling -- the default; Noctalia + grogu built around it\n'
        printf '  2) Hyprland     dynamic tiling, mirrors the niri keybinds\n'
        printf '  3) KDE Plasma   full desktop environment\n'
        printf 'Choice [%s]: ' "$def"
        sans=""
        read -r sans </dev/tty 2>/dev/null || sans=""
        case "$sans" in
            1) sessions=niri ;;
            2) sessions=hyprland ;;
            3) sessions=plasma ;;
            *) sessions="$def" ;;
        esac
    fi
    if [ -n "$sessions" ]; then
        export DOTCTL_SESSIONS="$sessions"
        say "session: $sessions"
    fi

    # Optional kernel pick, asked up front and applied once dotctl is built. The
    # default keeps the running kernel. KERNEL=<name> selects non-interactively;
    # KERNEL=keep (or empty, or any non-interactive run) leaves the kernel as-is.
    # CachyOS kernels are offered when the base is (or was detected as) CachyOS.
    eff_id="${base:-$_id}"
    kernel="${KERNEL:-}"
    if [ -z "$kernel" ] && [ "${NO_AUTO_INSTALL:-0}" != 1 ] && [ -r /dev/tty ]; then
        printf '\nSelect a kernel to install, or keep the current one:\n'
        printf '  1) keep current        (default)\n'
        printf '  2) linux               stock\n'
        printf '  3) linux-lts           long-term support\n'
        printf '  4) linux-zen           desktop-tuned\n'
        printf '  5) linux-hardened      security-hardened\n'
        if [ "$eff_id" = cachyos ]; then
            printf '  6) linux-cachyos       CachyOS default\n'
            printf '  7) linux-cachyos-lts   CachyOS LTS\n'
        fi
        printf 'Choice [1]: '
        kans=""
        read -r kans </dev/tty 2>/dev/null || kans=""
        case "$kans" in
            2) kernel=linux ;;
            3) kernel=linux-lts ;;
            4) kernel=linux-zen ;;
            5) kernel=linux-hardened ;;
            6) if [ "$eff_id" = cachyos ]; then kernel=linux-cachyos; fi ;;
            7) if [ "$eff_id" = cachyos ]; then kernel=linux-cachyos-lts; fi ;;
            *) kernel="" ;;
        esac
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

    # Apply the kernel pick (if any) before the long desktop install, so a bad pick
    # surfaces early. dotctl validates the name and wires it into the boot menu.
    case "$kernel" in
        "" | keep | KEEP)
            say "keeping the current kernel ($(uname -r))"
            ;;
        *)
            say "installing kernel $kernel and wiring the bootloader"
            dotctl kernel "$kernel" || say "kernel step failed -- continuing with the desktop install"
            ;;
    esac

    say "running dotctl all -- installing packages and deploying the desktop"
    dotctl all

    say "Thanatos Linux is installed. Log out (or reboot) and pick your session at the greeter -- niri is the default; Hyprland and KDE Plasma are there too if they installed."
}

main "$@"
