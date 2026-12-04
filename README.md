<p align="center">
  <img src="docs/banner.png" alt="Thanatos Linux — Niri + Noctalia desktop, installed and deployed by dotctl" width="820">
</p>

# Thanatos Linux

[![ci](https://github.com/foolish-dev/thanatos-linux/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/foolish-dev/thanatos-linux/actions/workflows/ci.yml?query=branch%3Amain)

> **A Niri + Noctalia desktop for Arch & CachyOS — installed and deployed by one Rust binary.**
>
> An AI coding agent, a wallpaper-driven theming engine that repaints 17 surfaces at once, an offensive-security MCP backend, and a fully themed editor / terminal / shell stack. *Every process must end.*

## Showcase

<p align="center">
  <img src="docs/shots/desktop.png" alt="The Thanatos Linux desktop: the Niri + Noctalia bar over the branded crimson reaper wallpaper" width="100%">
  <br><sub><b>the desktop</b> — Niri + Noctalia over the thanatos reaper wallpaper</sub>
</p>

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/shots/fastfetch.png" alt="fastfetch showing the torch logo and Thanatos Linux system specs"><br><sub><b>fastfetch</b> — the torch logo + system info</sub></td>
    <td width="50%" valign="top"><img src="docs/shots/launcher.png" alt="Noctalia app launcher listing BlackArch tools over the thanatos wallpaper"><br><sub><b>launcher</b> — Noctalia app launcher + BlackArch tools</sub></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/shots/tmux.png" alt="tmux split: btop system monitor, an eza file listing of the repo, and a git log graph, with the thanatos crimson powerline status and RAM bar"><br><sub><b>tmux</b> — btop · files · git, with the RAM-bar status</sub></td>
    <td width="50%" valign="top"><img src="docs/shots/lazygit.png" alt="lazygit TUI showing the repo branches, the commit log, and a config diff"><br><sub><b>lazygit</b> — the themed git UI</sub></td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/shots/nvim.png" alt="Neovim with the file-tree sidebar and init.lua open, syntax-highlighted in the thanatos palette"><br><sub><b>nvim</b> — file tree + init.lua, grogu-themed</sub></td>
    <td width="50%" valign="top"><img src="docs/shots/terminal.png" alt="a terminal with an eza file listing (Nerd Font icons) and a git log graph, in the thanatos palette"><br><sub><b>terminal</b> — eza listing + git log, grogu-painted</sub></td>
  </tr>
</table>

## Quickstart

One line on an Arch or CachyOS base:

```sh
curl -fsSL https://raw.githubusercontent.com/foolish-dev/thanatos-linux/main/install.sh | sh
```

It installs `git` + Rust if missing, clones this repo, builds `dotctl`, runs `dotctl all`, and brands the system **Thanatos Linux** (keeping `/etc/os-release` `ID` so pacman and tooling still see the base distro).

| Subcommand | What it does |
|---|---|
| `dotctl install` | Install every package and tool the tracked configs call |
| `dotctl deploy` | Symlink the configs into `~`, copy the wallpapers, enable the user units |
| `dotctl all` | Update the repo and `dotctl` itself, then `install` and `deploy` |

Both `install` and `deploy` are idempotent; `deploy` backs up anything it displaces to `~/.dotfiles-backup/<ts>/`. Arch Linux and CachyOS only — `dotctl` branches on `/etc/os-release`, and an unrecognised distro is treated as Arch.

## What's inside

| | |
|---|---|
| **Binary** | `dotctl` — one Rust crate (clap-derive + anyhow, no async), three subcommands |
| **Agent** | `teleia` wired to **9 MCP servers** (context7 · filesystem · github · fetch · scythe · playwright · sequential-thinking · memory · weather) |
| **Theming** | `grogu` repaints **17 targets** from each wallpaper, in one shot |
| **Editor** | Neovim — **102 plugins**, **34 LSPs**, **21 formatters**/linters, **4 DAP adapters** |
| **Offsec** | Scythe (150+ tools) on a loopback-pinned sandboxed unit + BlackArch repo (5,000+ packages), mainstream categories installed by default |
| **Desktop** | Niri (or Hyprland, or KDE Plasma) + Noctalia v5, kitty, tmux, zsh + starship, fastfetch, a themed login |

<details>
<summary><b>Install internals</b> — subcommands in full, by hand, distros, secrets</summary>

### By hand

```bash
git clone --depth 1 https://github.com/foolish-dev/thanatos-linux.git ~/thanatos-linux \
  && cargo install --path ~/thanatos-linux --locked && dotctl all
```

Needs `git` and `cargo` (install rustup if you don't have it). The clone is a shallow one: the history still carries the wallpapers this repo used to ship, so `--depth 1` skips ~185 MiB of it. `cargo install --path` builds `dotctl` into `~/.cargo/bin`; `dotctl all` pulls the repo, rebuilds itself if its own source changed, then runs `install` and `deploy`. (`cargo install --git` would download the whole ~200 MiB repo to build a 0.2 MiB crate, then clone it again.)

Or step by step:

```bash
cd ~/thanatos-linux
cargo build --release
./target/release/dotctl install   # tools + BlackArch (+ Chaotic AUR on Arch), idempotent
./target/release/dotctl deploy    # symlink .config/* + .local/bin/*, enable the units
# or: dotctl all
```

`install.sh` overrides: `BRANCH=`, `DOTFILES_DIR=`, `AUTO_INSTALL=1`, `KERNEL=`, `BASE=`, `SESSIONS=`. `--repo <path>` / `DOTFILES_REPO=` overrides the default `~/thanatos-linux` source.

On a terminal the installer also offers a **base pick** — `Arch`, `CachyOS`, or an Arch derivative — defaulting to what dotctl detects. The choice sets which repos dotctl configures: on a stock Arch box, picking CachyOS adds the `[cachyos]` optimized repos (via CachyOS's own `cachyos-repo.sh`, which detects your CPU's x86-64 level) and unlocks its kernels, while picking Arch forces the stock-Arch path (Chaotic-AUR for the helper). `BASE=cachyos` (or `DOTCTL_DISTRO=cachyos`) chooses non-interactively; `dotctl --distro cachyos install` does the same directly. A real CachyOS box is a no-op.

On a terminal the installer offers a **session pick** — one of `niri`, `Hyprland`, or `KDE Plasma` — defaulting to niri (the primary; Noctalia and grogu are built around it). The shared base installs whatever you pick; the choice only gates the three session packages. `SESSIONS=hyprland` (exported to dotctl as `DOTCTL_SESSIONS`; a comma list installs several at once) chooses non-interactively. dotctl remembers the pick in `$XDG_STATE_HOME/dotctl/sessions` (`~/.local/state/dotctl/sessions`), so a later `dotctl all` with no override keeps it; pass a new `SESSIONS=` (or delete that file) to change it. With nothing set or saved — e.g. a non-interactive run — all three install.

On **KDE Plasma**, which has no Noctalia to run the theming hook, dotctl seeds the thanatos crimson two ways (both once, so your own Plasma settings always win): a Breeze-Dark-based `~/.config/kdeglobals` with the crimson accent for Plasma's own chrome and Qt apps, and a KDE-only `~/.config/autostart/grogu-thanatos.desktop` that runs `grogu apply --theme thanatos` on login so the terminals, Neovim, fzf/starship/bat and the keyboard backlight match the niri session. It also installs the white skull launcher icon and points Kickoff at it (best-effort, only when you have not chosen your own), matching the Noctalia bar's skull.

On a terminal the installer offers a kernel pick — `linux`, `linux-lts`, `linux-zen`, `linux-hardened` (plus `linux-cachyos` / `linux-cachyos-lts` on CachyOS) — defaulting to the running kernel. `KERNEL=linux-zen` chooses non-interactively. The chosen kernel and its headers are installed and wired into the boot menu: GRUB is regenerated; for systemd-boot a loader entry is authored by cloning your current one (same `options` cmdline, repointed at the new kernel — an extra menu choice, your default is untouched); limine self-updates via its pacman hook. Re-run any time with `dotctl kernel <name>`.

### `dotctl install`

- **Repos:** BlackArch everywhere, plus Chaotic AUR on non-CachyOS hosts (both idempotent), and an AUR helper: `yay` from `[cachyos]` on CachyOS, from Chaotic AUR on Arch, or whichever of `yay`/`paru` is already present.
- **Quick-launch tools:** Wireshark, Metasploit, Burp Suite and nmap, which the Mod+Ctrl+W / M / B / N binds start (Burp Suite from BlackArch; each optional, a failure only warns). Also `zenity`, for the tracked `sudo-askpass` helper that lets teleia's agent (Mod+T) ask for the sudo password in a dialog. Mod+Ctrl+A's LM Studio is not installed: it is a proprietary AUR package, `lmstudio-bin`.
- **Base desktop** (`pacman -S`): niri, fuzzel and kitty, Firefox and Thunar (the Mod+B and Mod+E binds), plus what `config.kdl` and `.zshrc` call: wl-clipboard, wl-clip-persist, cliphist, xwayland-satellite, wireplumber, brightnessctl, zsh, starship, pkgfile (with its daily database timer), the JetBrainsMono Nerd font, and the Qt 5/6 Wayland plugins `QT_QPA_PLATFORM` asks for.
- **Tools:** tmux, fastfetch, neovim, lazygit, fwupd, `noctalia` (v5, from Arch `extra`), and what the configs call with no fallback: `git-delta`, `fzf`, `bat`, `btop`, `ripgrep`, `unzip`.
- **Our crates** (`cargo install --git`): grogu, teleia and scythe. A grogu older than 0.3.24 (the floor wallpaper-driven theming needs: the lightbar through z13ctl, the Hyprland border, and an accent and keyboard colour taken from the wallpaper itself) is rebuilt.
- **For teleia:** clangd, rust-analyzer + `rust-src`, Node.js + npm for the `npx`-launched MCP servers, and GitHub's `github-mcp-server` (AUR).
- **Text consoles:** a root oneshot unit (`thanatos-console-colors.service`) runs `setvtrgb /etc/thanatos/vtrgb` at boot, so Ctrl+Alt+F3 and friends get the thanatos crimson palette too.
- **Scythe:** the offensive-security MCP backend — `scythe-server` plus the `scythe-mcp` stdio bridge — run by `scythe-server.service` pinned to loopback (see Security).
- **ASUS laptops:** `rog-control-center` and the `asusctl` daemon, only where the ASUS notebook WMI device is present. On a **ROG Flow Z13** also `z13ctl-bin` (AUR) and [`armoury-crate`](https://github.com/foolish-dev/armoury-crate-linux) (`cargo install --git`), a terminal panel for power profiles, battery limit, fans and lighting. The **Armoury Crate key** opens it in a floating kitty window and closes it again (`rog-control-center` where it is not installed), and z13ctl is how grogu reaches the lightbar.
- **AUR:** the Bibata cursor theme the configs name, `sddm-theme-noctalia-git`, and `noctalia-unofficial-auth-agent-git` (built from a locally patched PKGBUILD, GCC 16 fix).
- **Login:** the noctalia SDDM theme via `/etc/sddm.conf.d/` with `sddm.service` enabled (never overriding a third-party display manager), seeded a **pinned crimson** by default and switchable with `dotctl greeter <crimson|cyber-blue|toxic-green|void-purple>` — which retints *only* the login from that reaper wallpaper (via `grogu apply --only sddm`) and pins it — or `dotctl greeter track` to let grogu follow the desktop wallpaper again, `dotctl greeter status` to inspect; `greetd` + `greetd-regreet` + `cage` with a noctalia-themed ReGreet config, kept as a disabled fallback.

### `dotctl deploy`

- Symlinks the `.config` set (`teleia, nvim, noctalia, fastfetch, tmux, fuzzel, gtk-3.0/4.0, kitty, lazygit, niri, hypr, opencode, qt5ct/6ct, bat, starship.toml, xdg-terminals.list`), the home dotfiles (`.zshrc, .editorconfig, .gitignore_global`) and every `.local/bin/*`, backing up whatever it displaces, and clears links an older deploy left for dropped files.
- Rebuilds bat's theme cache, so delta (git's pager) finds the grogu theme `.gitconfig` names.
- Copies `wallpapers/` into `~/Pictures/Wallpapers` as real files, so a stray `cp` (the greeter's background sync) cannot write back into the repo.
- Deploys the tracked `.gitconfig` through an untracked `~/.gitconfig` include-stub and seeds the `~/.gitconfig.local` identity.
- Links the user systemd units, runs `daemon-reload`, and enables scythe-server, `bb-auth.service` and `fwupd-check.timer` — each skipped with a hint when its binary is absent.

### `dotctl all`

Clones or pulls the repo (rebuilding `dotctl` if its own source changed, then carrying on as the new binary), clones or updates the private `foolish-dev/niri-wallpapers` into `wallpapers/` (owner-only — their redistribution was never cleared, so others bring their own to `~/Pictures/Wallpapers`), then runs `install` and `deploy`.

### Supported distros

| | Arch (and `ID_LIKE=arch`) | CachyOS |
|---|---|---|
| AUR helper | bootstrapped from Chaotic-AUR | `pacman -S yay` from `[cachyos]` |
| Chaotic-AUR | added (the only helper source) | skipped — `[cachyos]` provides yay/paru |
| BlackArch | added (appended last) | same |
| Noctalia | `noctalia` (v5) from `extra` | same |
| Display manager | `sddm.service` | same, unless another greeter owns `/etc/greetd/config.toml` |

On any host without `pacman`, package steps warn and continue. `--no-aur-helper` stops dotctl installing a helper (AUR-only add-ons are then skipped). `dotctl` never takes over a login screen somebody else configured — a `greetd` whose session is neither `regreet` nor `agreety` (e.g. CachyOS's `noctalia-greeter`) is left alone.

### Secrets

Two keys are read from the login keyring (gnome-keyring's Secret Service) by the program that needs them, at startup — never in a tracked file, never exported into the session environment. Store each once:

```bash
# teleia's / opencode's GitHub MCP server, via ~/.local/bin/github-mcp
secret-tool store --label='GitHub token (github-mcp-server)' service github-mcp-server
# avante in Neovim
secret-tool store --label='Anthropic API key (avante)' service anthropic
```

For GitHub, a fine-grained token limited to the repos the agent may touch is safer than `gh`'s own. An exported `GITHUB_PERSONAL_ACCESS_TOKEN` still takes precedence.

</details>

<details>
<summary><b>Security</b> — Scythe's unauthenticated API, pinned to loopback</summary>

[**Scythe**](https://github.com/foolish-dev/scythe) is a Rust MCP backend exposing 150+ offensive-security tools, shipped as a systemd user unit plus the `scythe-mcp` stdio bridge MCP clients call. **The API is unauthenticated — `/api/command` executes arbitrary shell as your user — so it must never be reachable off loopback.** The layers, each failing closed:

- **Sandbox:** the unit runs with `ProtectSystem=strict`, `ProtectHome=read-only`, `PrivateTmp`, `NoNewPrivileges`, and an `InaccessiblePaths=` mask over the credential stores a file-read primitive goes for first — `.ssh`, `.gnupg`, `.claude`, the login keyring, the cloud CLI configs.
- **Bind:** `scythe-server` honours `SCYTHE_HOST`, and the unit pins it to loopback both ways — `ExecStart … --host 127.0.0.1` and `SCYTHE_HOST=127.0.0.1` — so it binds `127.0.0.1` outright.
- **The bind, checked:** a flag or build could still drift the socket elsewhere, so a second, independent guard checks the property itself. `ExecStartPost=` runs `scythe-assert-loopback`, which asks `ss` what the main process actually bound and takes the unit down if the answer is anything but `127.0.0.1`/`[::1]`, or can't be established.
- **Host:** a loopback bind doesn't keep out the browser on the same machine. A page that DNS-rebinds its hostname to `127.0.0.1` reaches the port same-origin, so `scythe-server` itself refuses any request whose `Host` is not a loopback name.

Don't rely on systemd's `IPAddress*` directives here: a *user* manager cannot install a cgroup BPF firewall, and silently doesn't. The CLI tools live in [BlackArch](https://blackarch.org): `dotctl install` wires its repo via upstream `strap.sh`, so `pacman -S <tool>` reaches over 5,000 packages. It then pulls the mainstream categories (`scanner`, `recon`, `webapp`, `exploitation`, `fuzzer`, `cracker`, `networking` — edit `DEFAULT_BLACKARCH_CATEGORIES`), expanding each group and installing a package at a time so one breakage skips only that package; it filters out anything already installed first (so a re-run is one `pacman -Qq`, not thousands of no-ops), never runs a full upgrade, and never aborts the install. `blackarch-install-all` is still the everything-including-the-long-tail escape hatch.

</details>

<details>
<summary><b>Components</b> — dotctl, teleia, grogu, Neovim, tmux, Noctalia, fastfetch</summary>

**`dotctl`** is the in-tree Rust binary that replaced the old `install.sh` + `deploy.sh` pair. Clap-derive CLI, anyhow errors, no async runtime.

[**teleia**](https://github.com/foolish-dev/teleia) (τέλεια — "perfect") is a single-binary TUI coding agent. `.config/teleia/config.toml` wires `context7`, `filesystem`, `github`, `fetch`, `scythe`, `playwright`, `sequential-thinking`, `memory`, and `weather` — drop-in compatible with any other MCP client. Its `filesystem` server reaches the project folders, not all of `~`. `dotctl install` cargo-installs it from upstream.

[**grogu**](https://github.com/foolish-dev/grogu) paints **17 targets** from one palette in one shot: niri, Hyprland, kitty, ghostty, tmux, Neovim, teleia, Noctalia, the SDDM greeter background, the keyboard backlight, fzf, starship, fuzzel, lazygit, bat/delta, the fastfetch logo and btop (this desktop ships kitty only, so its hooks pass `--no-ghostty`). On this desktop everything follows the wallpaper — the Noctalia hooks run `grogu apply --extract` on every wallpaper change and at login, so the bar, GTK and Qt apps, niri's focus ring, Hyprland's active border, the terminals and editors, the **keyboard backlight and the Flow Z13's lightbar** all take a palette extracted from the image. Three things stay the fixed **thanatos** crimson: KDE Plasma (it has no wallpaper hook, so its autostart runs `grogu apply --theme thanatos`), the login screen until you run `dotctl greeter track`, and the text consoles. To pin the desktop instead, change the two hooks in `.config/noctalia/config.toml` to `--theme thanatos`, or to any accent with `--color <hex>`. `dotctl install` cargo-installs it from upstream.

**Neovim** — lazy.nvim + Mason, kitchen-sink config:

- **102 plugins** lazy-loaded by event, ft, or key.
- **34 LSPs** auto-installed via `mason-lspconfig` — lua, rust, go, python (pyright + ruff), C/C++, zig, every JS/TS framework (ts, vue, svelte, astro, prisma, tailwind, graphql), the IaC set (yaml, terraform, helm, ansible, docker), and the long tail (elixir, kotlin, jdtls, intelephense, solargraph, texlab, marksman). `ocamllsp`, `hls`, `nil_ls`, `cmake` are omitted by default — install opam / ghcup / etc. and append to `lsp.lua`.
- **21 formatters** + linters via `mason-tool-installer` (stylua, prettierd, ruff, black, shellcheck, hadolint, eslint_d, gofumpt, alejandra, buf, …) and **4 DAP adapters** via `mason-nvim-dap` (codelldb, debugpy, delve, js-debug-adapter). `nvim-lint` skips any binary that hasn't landed yet.
- **AI:** `opencode` (teleia popup), `copilot.lua`, `avante`, `codecompanion`. **Test/debug:** `neotest`, `nvim-dap` + ui, `rustaceanvim`, `crates.nvim`, `go.nvim`, `typescript-tools`, `venv-selector`. **Editor:** `flash`, `vim-illuminate`, `nvim-spectre`, `nvim-ufo`, `harpoon` v2, `oil`, `mini.*`, `yanky`, `undotree`. **UI:** `lualine`, `bufferline`, `dropbar`, `noice`, `alpha`, `fidget`, `aerial`, `zen-mode`, `nvim-colorizer`, `rainbow-delimiters`, `treesitter-context`. **Sessions:** `persistence.nvim`, `project.nvim`.

tokyonight base, repainted to thanatos live by `grogu` via `colors/grogu.vim` (gitignored); `nvim-treesitter` pinned to `master` so the legacy `configs.setup()` API stays available.

**tmux** — `C-a` prefix, thanatos powerline status, RAM-bar fragment under `.config/tmux/scripts/mem.sh`, and a `grogu.conf` slot (gitignored) the theme propagator writes to.

[**Noctalia**](https://github.com/noctalia-dev/noctalia) v5 is a Wayland shell: bar, dock, panels, notifications, lock screen, app launcher. `config.toml` selects the `Grogu` palette (written to `palettes/Grogu.json`, gitignored) on every wallpaper change; it also blurs the wallpaper into niri's overview backdrop and shows the tracked avatar. Bar tuned to transparency-blur, no active-window title.

**BlackArch launcher category** — the in-repo plugin at `.local/share/noctalia/plugins/blackarch` registers a launcher provider: type `/ba` for a BlackArch category listing every installed tool (from `blackarch-launchers`' `tools.tsv` cache), with a chip per BlackArch group, each launched in a held kitty window; the tools also surface in unprefixed search. The index also files the well-known tools Arch packages itself (nmap, metasploit, hashcat, john, sqlmap, aircrack-ng and some sixty more), which belong to no BlackArch group, under the matching categories; leaves out a tool whose binary cannot be run; and is re-read each time the launcher opens, so a rerun of `blackarch-launchers` after installing tools shows at once. A tool in several groups appears under the chip of its first one only: a launcher row carries a single category. `dotctl deploy` runs `blackarch-launchers` to build the cache, symlinks the plugin into Noctalia's local plugin source, and `config.toml`'s `[plugins]` enables it. Noctalia's built-in left-hand category list is desktop-entry-only, so a provider is the sanctioned way to add one. On a **KDE Plasma** host (which has no Noctalia provider), `blackarch-launchers` also builds a categorised Kickoff menu — a *BlackArch* top-level with a submenu per group — from the same cache; its `.desktop` entries live in an isolated dir that a merged XDG menu pulls in via `<AppDir>`, so they appear in Kickoff but never clutter the Noctalia launcher.

**Live (video) wallpapers** — optional, via Noctalia's [Video Wallpaper plugin](https://noctalia.dev/plugins/official/mpvpaper) (needs `mpvpaper` + `mpv`). The plugin doesn't fire the `wallpaper_changed` hook, so `.local/bin/live-wallpaper-theme` bridges it: samples a frame 40% into the clip and runs `grogu apply --extract --reload`, so the palette tracks the video. The `live-wallpaper-theme.path` unit (enabled by `dotctl deploy`, gated on `mpvpaper`) watches the plugin's `assignments.json` and reruns it on every change, hands-free.

**fastfetch** — a `config.jsonc` with the Thanatos torch logo (Unicode braille art, regenerated from `thanatos-torch.png`), OS, kernel, shell, and color blocks.

</details>

<details>
<summary><b>Repo layout</b></summary>

```
.
├── assets/                                  # the avatar, greetd/ReGreet + SDDM + Plasma kdeglobals + launcher skull + Scythe Host guard compiled into dotctl
├── wallpapers/                              # gitignored: dotctl all clones the private niri-wallpapers here
├── .config/
│   ├── teleia/config.toml                   # 9 MCP servers
│   ├── nvim/                                # lazy.nvim + Mason, 102 plugins, 34 LSPs
│   ├── tmux/                                # tmux.conf, scripts/mem.sh
│   ├── noctalia/                            # config.toml (v5), avatar.jpg → assets/; grogu writes palettes/Grogu.json
│   ├── fastfetch/config.jsonc               # terminal banner
│   ├── bat/themes/                          # delta's syntax theme: grogu writes grogu.tmTheme live; thanatos_night fallback (tokyonight.nvim, Apache-2.0)
│   └── systemd/user/                        # deployed as a REAL dir; units symlinked one by one
│       ├── scythe-server.service         # :8888, loopback-pinned at install
│       ├── fwupd-check.service              # report-only LVFS check, no sudo
│       └── fwupd-check.timer                # monthly, armed by dotctl deploy
├── .local/bin/
│   ├── scythe-mcp                        # stdio bridge for MCP clients
│   ├── github-mcp                           # GitHub's MCP server, token from the keyring
│   ├── scythe-assert-loopback            # ExecStartPost= bind check, fails closed
│   └── dotfiles-check                       # health check: links, units, the shell, and what dotctl install set up
├── src/                                     # dotctl — Rust installer/deployer
│   ├── main.rs                              # CLI, main(), SELF_SOURCE (the files the self-rebuild fingerprints)
│   ├── install.rs                           # install(): every step of dotctl install, in order
│   ├── deploy.rs                            # deploy(): config/unit/bin symlinks, wallpapers, gitconfig stub, user units
│   ├── update.rs                            # clone/pull the checkout + conflict guards; fingerprint and self-rebuild
│   ├── packages.rs                          # pacman, AUR and cargo install --git helpers; AUR helper choice
│   ├── distro.rs                            # os-release → Distro; pacman.conf, chaotic-aur and BlackArch repos
│   ├── login.rs                             # SDDM theme + cursor, greetd/ReGreet fallback, display-manager guard
│   ├── hardware.rs                          # AMD XDNA NPU and ASUS ROG detection, NPU memlock drop-in
│   ├── util.rs                              # info/ok/warn, run, command_exists, sudo_write
│   └── testutil.rs                          # test-only git() helper the unit tests share
├── tests/                                   # hermetic suites (bash), all run in CI
│   ├── scythe-assert-loopback.sh         # cases over the bind check
│   ├── mkproj.sh                            # cases over the scaffolder
│   ├── config-syntax.sh                     # parses every tracked config
│   ├── readme-counts.sh                     # README's LSP/formatter/DAP tallies still match the config
│   ├── readme-tree.sh                       # this tree lists exactly tests/*.{sh,py}
│   ├── dotfiles-check.sh                    # cases over the health check
│   ├── github-mcp.sh                        # the launcher never starts tokenless, never prints it
│   ├── fwupd-check.sh                       # the firmware notice retries until delivered
│   ├── bin-helpers.sh                       # sddm-theme, gclone, proj, dev, cheat and the rest
│   ├── blackarch-launchers.sh               # the /ba tool-index builder's edges (groups, binaries, cleanup)
│   ├── blackarch-install-all.sh             # the resilient BlackArch bulk installer's loop + guards
│   └── dotctl-selfupdate.sh                 # dotctl's self-rebuild, on the built binary
├── .github/workflows/ci.yml                 # rust; shell (shellcheck + the suites); configs (every parser, in Arch)
├── .github/workflows/mcp-pins.yml           # weekly: is every pinned MCP server still npm's latest?
├── .github/scripts/check-mcp-pins.py        # what mcp-pins.yml runs
├── Cargo.toml                               # crate manifest (clap-derive + anyhow)
└── Cargo.lock                               # locked
```

</details>

## See also

**[foolish-dev/distro-work](https://github.com/foolish-dev/distro-work)** — the earlier Tokyo Night + pywal take on the same Arch / CachyOS + Niri idea, before this Noctalia + grogu one.
