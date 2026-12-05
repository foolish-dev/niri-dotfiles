<p align="center">
  <img src="docs/banner.png" alt="Thanatos Linux — Niri + Noctalia desktop, installed and deployed by dotctl" width="820">
</p>

<p align="center">
  <a href="https://buymeacoffee.com/cardoffoolm"><img src="https://raw.githubusercontent.com/foolish-dev/foolish-dev/main/assets/coffee.svg" alt="Buy me a coffee — support foolish-dev" width="260"></a>
</p>

# Thanatos Linux

Arch and CachyOS desktop dotfiles, installed and deployed by one Rust binary.

[![ci](https://github.com/foolish-dev/thanatos-linux/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/foolish-dev/thanatos-linux/actions/workflows/ci.yml?query=branch%3Amain)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

This repo is a complete desktop on top of an Arch or CachyOS base. You get a Niri session (Hyprland and KDE Plasma are optional), the Noctalia v5 shell, and theming from grogu that follows the wallpaper. It also ships a Neovim / kitty / tmux / zsh stack, the teleia coding agent, and an offensive-security toolkit: the Scythe MCP server plus BlackArch. A Rust CLI, `dotctl`, installs the packages and symlinks the configs into `$HOME`.

<p align="center">
  <img src="docs/shots/desktop.png" alt="The Thanatos Linux desktop: the Niri + Noctalia bar over the branded crimson reaper wallpaper" width="100%">
</p>

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/shots/fastfetch.png" alt="fastfetch showing the reaper logo and Thanatos Linux system specs"><br><sub><b>fastfetch</b> — reaper logo + system info</sub></td>
    <td width="50%" valign="top"><img src="docs/shots/launcher.png" alt="Noctalia app launcher listing BlackArch tools over the thanatos wallpaper"><br><sub><b>launcher</b> — Noctalia launcher + BlackArch tools</sub></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/shots/tmux.png" alt="tmux split: btop system monitor, an eza file listing of the repo, and a git log graph, with the thanatos crimson powerline status and RAM bar"><br><sub><b>tmux</b> — btop, files and git, with the RAM-bar status</sub></td>
    <td width="50%" valign="top"><img src="docs/shots/lazygit.png" alt="lazygit TUI showing the repo branches, the commit log, and a config diff"><br><sub><b>lazygit</b> — themed git UI</sub></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/shots/nvim.png" alt="Neovim with the file-tree sidebar and init.lua open, syntax-highlighted in the thanatos palette"><br><sub><b>nvim</b> — file tree + init.lua, grogu-themed</sub></td>
    <td width="50%" valign="top"><img src="docs/shots/terminal.png" alt="a terminal with an eza file listing (Nerd Font icons) and a git log graph, in the thanatos palette"><br><sub><b>terminal</b> — eza listing + git log</sub></td>
  </tr>
</table>

## Features

- **One installer.** `dotctl` is a single Rust crate (clap + anyhow, no async). Every step is idempotent and safe to re-run.
- **Three sessions.** Niri is the default. Hyprland (`.config/hypr/hyprland.lua`) mirrors the Niri keybinds. KDE Plasma is a full DE alternative. You pick which ones to install.
- **Noctalia v5 shell.** Bar, launcher, control center, lock screen and wallpaper picker. An in-repo launcher plugin adds a `/ba` category that lists the installed BlackArch tools.
- **Wallpaper-driven theming.** The Noctalia hooks run `grogu apply --extract` on every wallpaper change and at login. That repaints the shell palette, GTK/Qt, the Niri/Hyprland borders, the terminals, Neovim and the ASUS keyboard backlight. Video wallpapers are handled by a `live-wallpaper-theme.path` unit.
- **Fixed crimson where there is no hook.** KDE Plasma, the SDDM login and the text consoles keep the `thanatos` crimson.
- **Neovim.** lazy.nvim + Mason, with 34 LSPs, 21 formatters/linters and 4 DAP adapters auto-installed. tokyonight is the base, repainted by grogu.
- **teleia agent** (Mod+T). Runs local models through ogre (`ogre.service`). Wired only to the Scythe MCP server, plus rust-analyzer and clangd as language servers.
- **Scythe** offensive-security MCP server, run as a sandboxed systemd user unit that is pinned to loopback.
- **BlackArch.** The repo is added and seven default tool categories are installed.
- **Kernel and bootloader.** `dotctl kernel` installs an alternative kernel and adds it to the boot menu.
- **Branding.** `/etc/os-release` `NAME`/`PRETTY_NAME` become "Thanatos Linux". `ID` is left alone, so pacman and other tooling still see the base distro.
- **ASUS ROG extras.** On ASUS laptops it installs `rog-control-center`. On a ROG Flow Z13 it also installs `z13ctl-bin` and [`armoury-crate`](https://github.com/foolish-dev/armoury-crate-linux), and on AMD NPUs it installs XRT + FastFlowLM. Each piece is detected from the hardware.

## Install

On an Arch or CachyOS base, as your normal user (not root). `git` must already be installed:

```sh
curl -fsSL https://raw.githubusercontent.com/foolish-dev/thanatos-linux/main/install.sh | sh
```

`install.sh` does the following, in order:

1. Offers to install `rustup` if `cargo` is missing.
2. Asks for the base, session and kernel (see below).
3. Shallow-clones the repo to `~/thanatos-linux`.
4. Builds `dotctl` with `cargo install --path ... --locked`.
5. Runs `dotctl kernel <name>` if you picked a kernel.
6. Runs `dotctl all`.

On a terminal it asks three questions. Set the environment variables to skip the prompts:

| Variable | Values | Default |
|---|---|---|
| `BASE` (or `DOTCTL_DISTRO`) | `arch`, `cachyos`, `derivative` | detected from `/etc/os-release`. `cachyos` on stock Arch adds the `[cachyos]` repo. |
| `SESSIONS` | `niri`, `hyprland`, `plasma`, or a comma list | last saved pick. With nothing saved: niri when prompted, all three when not. |
| `KERNEL` | `linux`, `linux-lts`, `linux-zen`, `linux-hardened`, plus `linux-cachyos` / `linux-cachyos-lts` on CachyOS | keep the running kernel |
| `DOTFILES_DIR` | clone path | `~/thanatos-linux` |
| `BRANCH` | branch or tag | `main` |
| `AUTO_INSTALL=1` / `NO_AUTO_INSTALL=1` | install rustup without asking / never prompt | — |

To install by hand:

```bash
git clone --depth 1 https://github.com/foolish-dev/thanatos-linux.git ~/thanatos-linux
cargo install --path ~/thanatos-linux --locked
dotctl all
```

When you log back in, pick your session at the greeter.

## Usage

```text
dotctl [--repo <path>] [--distro <arch|cachyos|derivative>] <command>
```

| Command | What it does |
|---|---|
| `dotctl install [--no-aur-helper]` | Install every package and tool the configs call (see below). |
| `dotctl deploy` | Symlink the configs into `$HOME`, copy wallpapers, set up git config, enable the user units. |
| `dotctl all [--no-aur-helper]` | Clone or pull the repo. If its own source changed, rebuild and re-exec. Then `install` + `deploy`. |
| `dotctl kernel <name>` | Install `<name>` + `<name>-headers` and wire the boot menu. GRUB: runs `grub-mkconfig`. systemd-boot: clones your current loader entry. limine: relies on its pacman hook. |
| `dotctl greeter <variant\|track\|status>` | Pin the SDDM login to a reaper variant (`crimson`, `cyber-blue`, `toxic-green`, `void-purple`), let it follow the desktop wallpaper again (`track`), or show its state. |

`--repo` / `DOTFILES_REPO` sets the checkout (default `~/thanatos-linux`). `--distro` / `DOTCTL_DISTRO` overrides distro detection. `--no-aur-helper` never installs an AUR helper; AUR-only add-ons are then skipped with a warning.

### What `dotctl install` sets up

- **Repos.** BlackArch everywhere (via upstream `strap.sh`, SHA-pinned). Chaotic-AUR on non-CachyOS hosts. `[cachyos]` if you chose CachyOS on stock Arch. An AUR helper: `yay` from `[cachyos]` or Chaotic-AUR, or an existing `yay`/`paru`.
- **Sessions.** `niri`, `hyprland` (+ `grim`, `slurp`) and/or `plasma-desktop` with its applets, per `DOTCTL_SESSIONS`. The pick is saved to `$XDG_STATE_HOME/dotctl/sessions` and reused by later runs.
- **Desktop base.**
  - Apps and Wayland tooling: fuzzel, kitty, Firefox, Thunar, wl-clipboard, wl-clip-persist, cliphist, xwayland-satellite, wireplumber, brightnessctl.
  - Theme assets: JetBrainsMono Nerd Font, Cantarell, Papirus (+ `papirus-folders`), adw-gtk-theme, qt5ct/qt6ct, Kvantum, Qt 5/6 Wayland plugins, Bibata cursor.
- **Shell and tools.** zsh, starship, zoxide, direnv, pkgfile (+ its database), tmux, fastfetch, neovim, lazygit, git-delta, fzf, bat, ripgrep, unzip, fwupd, `noctalia`.
- **Our crates** (`cargo install --git`):
  - [grogu](https://github.com/foolish-dev/grogu). Rebuilt if older than 0.3.24.
  - [teleia](https://github.com/foolish-dev/teleia).
  - [scythe](https://github.com/foolish-dev/scythe).
  - [ogre](https://github.com/foolish-dev/ogre), plus `llama-cpp` for its `llama-server`.
- **For the agents.** clangd, rust-analyzer + `rust-src`, Node.js/npm (for `npx` MCP servers), `github-mcp-server-bin`, libsecret, and zenity for the `sudo-askpass` helper.
- **Offsec.** The default BlackArch categories (`scanner`, `recon`, `webapp`, `exploitation`, `fuzzer`, `cracker`, `networking`). They are installed one package at a time, so a single broken package does not stop the rest. Also Wireshark, Metasploit, Burp Suite and nmap for the quick-launch binds.
- **Login.**
  - The Noctalia SDDM theme, set in `/etc/sddm.conf.d/` with `sddm.service` enabled.
  - greetd + ReGreet + cage as a disabled fallback.
  - The Noctalia polkit auth agent, built from a patched PKGBUILD.
  - A display manager configured by someone else is never taken over.
- **Hardware.** iio-sensor-proxy, `iio-niri` and `wvkbd` for tablet rotation and the on-screen keyboard. The ASUS / Flow Z13 / NPU packs, when that hardware is detected.
- **Consoles.** `thanatos-console-colors.service` applies a crimson VT palette at boot.

Most steps are optional: a failure warns and the install continues. Only a missing `git` stops the run.

### What `dotctl deploy` does

- Symlinks the `.config` entries: `teleia`, `nvim`, `noctalia`, `fastfetch`, `tmux`, `fuzzel`, `gtk-3.0`, `gtk-4.0`, `kitty`, `lazygit`, `niri`, `hypr`, `opencode`, `qt5ct`, `qt6ct`, `bat`, `starship.toml`, `xdg-terminals.list`.
- Symlinks `.zshrc`, `.editorconfig`, `.gitignore_global` and every `.local/bin/*`.
- Moves anything it displaces into `~/.dotfiles-backup/<timestamp>/`.
- Includes the tracked `.gitconfig` from an untracked `~/.gitconfig` stub and seeds `~/.gitconfig.local` for your identity.
- Copies `wallpapers/` into `~/Pictures/Wallpapers`. The default set is a private owner-only repo that `dotctl all` clones; bring your own otherwise.
- One-time seeds: the crimson SDDM greeter, a crimson Plasma `kdeglobals`, a Plasma autostart that runs `grogu apply --theme thanatos`, the skull Kickoff icon, a minimal `btop.conf`.
- Enables these user units. Each one is skipped when its binary is missing:
  - `scythe-server.service`
  - `ogre.service` (teleia's local model server on `127.0.0.1:11435`)
  - `bb-auth.service`
  - `fwupd-check.timer` (monthly, report-only)
  - `live-wallpaper-theme.path` (needs `mpvpaper`)
- Links the BlackArch launcher plugin and builds its tool index.
- Mirrors the GTK settings into gsettings.

Run `dotfiles-check` afterwards. It checks the links, the units and the shell.

## Keybinds

The same binds are defined in `.config/niri/config.kdl` and `.config/hypr/hyprland.lua`. `Mod` is Super. Niri's `Mod+Shift+/` shows the full list.

| Keys | Action |
|---|---|
| `Mod+Return` / `Mod+Shift+Return` | kitty / floating kitty |
| `Mod+D`, `Mod+Space` | Noctalia launcher |
| `Mod+Q` | close window |
| `Mod+H/J/K/L` (or arrows) | focus; add `Shift` to move |
| `Mod+1..9` / `Mod+Shift+1..9` | focus workspace / move window to it |
| `Mod+F` / `Mod+Shift+F` | maximize / fullscreen |
| `Mod+T` | teleia in a floating kitty |
| `Mod+N` | Neovim |
| `Mod+B` / `Mod+E` | Firefox / Thunar |
| `Mod+V` | clipboard history (cliphist + fuzzel) |
| `Mod+S` / `Mod+Comma` | Noctalia control center / settings |
| `Mod+W` / `Mod+Shift+W` / `Mod+R` | wallpaper picker / video wallpaper picker / random wallpaper |
| `Mod+Escape` | lock |
| `Mod+Ctrl+W` / `B` / `M` / `N` | Wireshark / Burp Suite / Metasploit / nmap shell |
| `Mod+Ctrl+T` | btop |
| `Mod+O` | toggle the on-screen keyboard (wvkbd) |
| `Print`, `Mod+Print`, `Mod+Shift+Print` | screenshots |
| Armoury Crate key | toggle `armoury-crate` (falls back to `rog-control-center`) |
| `Mod+Shift+E` | quit the session |

The tmux prefix is `C-a`. `cheat tmux` and `cheat nvim` print those keybinds.

## Configuration

| What | Where |
|---|---|
| Wallpaper → theme hooks | `.config/noctalia/config.toml` `[hooks]`. Change `--extract` to `--theme thanatos`, or use `--color <hex>`, to pin a fixed accent. |
| Login screen | `dotctl greeter …` (pinned crimson by default) |
| teleia MCP servers / LSPs | `.config/teleia/config.toml` |
| opencode | `.config/opencode/opencode.json` |
| BlackArch default categories | `DEFAULT_BLACKARCH_CATEGORIES` in `src/packages.rs`. `blackarch-install-all` installs everything. |
| Git identity | `~/.gitconfig.local` (untracked) |

### Secrets

API keys are read from the login keyring (Secret Service) by the program that needs them. They are never kept in a tracked file. Store each one once:

```bash
# GitHub MCP server (opencode, via ~/.local/bin/github-mcp)
secret-tool store --label='GitHub token (github-mcp-server)' service github-mcp-server
# avante / codecompanion in Neovim
secret-tool store --label='Anthropic API key (avante)' service anthropic
```

An exported `GITHUB_PERSONAL_ACCESS_TOKEN` takes precedence over the keyring.

## Security

[Scythe](https://github.com/foolish-dev/scythe)'s HTTP API is unauthenticated: `/api/command` runs arbitrary shell commands as your user. It must never be reachable from off the machine. `scythe-server.service` layers these protections:

- **Bind.** `ExecStart` passes `--host 127.0.0.1 --port 8888`, and the unit also sets `SCYTHE_HOST=127.0.0.1`.
- **Bind check.** `ExecStartPost=scythe-assert-loopback` asks `ss` what the process actually bound. It stops the unit unless the answer is `127.0.0.1` or `[::1]`.
- **Host header.** `scythe-server` rejects any request whose `Host` is not a loopback name. This blocks DNS-rebinding from a browser on the same machine.
- **Sandbox.** The unit sets `ProtectSystem=strict`, `ProtectHome=read-only`, `PrivateTmp` and `NoNewPrivileges`. `InaccessiblePaths=` masks `.ssh`, `.gnupg`, `.claude`, the keyrings and the cloud CLI configs. There are also CPU, memory and task limits.

MCP clients reach the server through the `scythe-mcp` stdio bridge in `.local/bin`.

## Layout

```text
.
├── install.sh                               # curl | sh bootstrap: prompts, clone, build dotctl, dotctl all
├── src/                                     # dotctl
│   ├── main.rs                              # CLI and dispatch
│   ├── install.rs                           # dotctl install, step by step
│   ├── deploy.rs                            # dotctl deploy: links, seeds, user units
│   ├── update.rs                            # repo clone/pull, self-rebuild fingerprint
│   ├── packages.rs                          # pacman / AUR / cargo-git helpers, BlackArch categories
│   ├── distro.rs                            # os-release detection, branding, repo setup
│   ├── kernel.rs                            # dotctl kernel + bootloader wiring
│   ├── greeter.rs                           # dotctl greeter
│   ├── login.rs                             # SDDM theme, greetd/ReGreet fallback
│   ├── hardware.rs                          # NPU and ASUS ROG detection
│   ├── util.rs                              # logging, run, sudo_write
│   └── testutil.rs                          # shared test helper
├── assets/                                  # greetd, SDDM and Plasma files, avatar, skull icon (compiled into dotctl)
├── .config/                                 # niri, hypr, noctalia, nvim, kitty, tmux, teleia, opencode, systemd/user, ...
├── .local/bin/                              # scythe-mcp, scythe-assert-loopback, github-mcp, dotfiles-check, blackarch-*, helpers
├── .local/share/noctalia/plugins/blackarch/ # the /ba launcher provider
├── docs/                                    # banner and screenshots, plus the scripts that generate them
├── tests/                                   # hermetic suites, all run in CI
│   ├── bin-helpers.sh                       # the small .local/bin helpers
│   ├── blackarch-install-all.sh             # the resilient BlackArch bulk installer
│   ├── blackarch-launchers.sh               # the /ba tool-index builder
│   ├── config-syntax.sh                     # parses every tracked config
│   ├── dotctl-selfupdate.sh                 # dotctl's self-rebuild, on the built binary
│   ├── dotfiles-check.sh                    # the post-deploy health check
│   ├── fwupd-check.sh                       # firmware notice delivery
│   ├── github-mcp.sh                        # never starts tokenless, never prints the token
│   ├── mkproj.sh                            # the project scaffolder
│   ├── readme-counts.sh                     # README's LSP/formatter/DAP counts match the Neovim config
│   ├── readme-tree.sh                       # this tree lists exactly tests/*.{sh,py}
│   └── scythe-assert-loopback.sh            # the Scythe bind check
├── .github/workflows/                       # ci.yml (rust, shell, configs); mcp-pins.yml (weekly MCP pin check)
└── Cargo.toml
```

## Development

CI (`.github/workflows/ci.yml`) runs three jobs. To run them locally:

```bash
# rust
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo build --all-targets --locked
tests/dotctl-selfupdate.sh target/debug/dotctl
cargo test --locked

# shell (CI pins ShellCheck 0.11.0)
shellcheck install.sh .local/bin/* tests/*.sh .config/tmux/scripts/*.sh docs/*.sh
for t in scythe-assert-loopback mkproj dotfiles-check github-mcp fwupd-check \
         bin-helpers blackarch-launchers blackarch-install-all readme-counts readme-tree; do
  "tests/$t.sh"
done

# configs (CI runs this in an Arch container with every parser installed)
REQUIRE_PARSERS=1 tests/config-syntax.sh
```

`tests/readme-counts.sh` and `tests/readme-tree.sh` check this README. Update it when you change the Neovim LSP/tool lists or add a test suite.

## Support

Thanatos Linux is a one-person project — the dotfiles, `dotctl`, grogu, teleia, ogre and the HERETIC models all come from the same desk. If it saved you a weekend of ricing, you can [buy me a coffee](https://buymeacoffee.com/cardoffoolm). Optional, always; the repo stays free and MIT either way.

## License

[MIT](LICENSE).

See also [foolish-dev/distro-work](https://github.com/foolish-dev/distro-work), an earlier Tokyo Night + pywal take on the same idea.
