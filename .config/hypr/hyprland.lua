-- =============================================================================
-- Hyprland Lua Config -- Arch/CachyOS / Noctalia Shell / Cybersecurity
-- ~/.config/hypr/hyprland.lua
--
-- A Hyprland alternative to the niri session (.config/niri/config.kdl): same
-- keybinds, apps, environment and Noctalia integration. Hyprland 0.57 switched
-- to a Lua config and dropped the old hyprland.conf format, so this is Lua.
-- Pick "Hyprland" at the greeter.
--
-- Not ported (niri-specific): scrollable columns (dwindle here), niri's
-- per-window xray blur (global in `decoration` here). The active border
-- follows the wallpaper as niri's focus ring does: grogu writes its colour to
-- grogu.lua, loaded below. Docs: https://wiki.hypr.land/configuring/
-- =============================================================================

-- Monitors: auto-detect. Adjust per hardware, e.g.:
--   hl.monitor({ output = "eDP-1", mode = "2560x1600@180", position = "0x0", scale = "1.333" })
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- Environment ---------------------------------------------------------------
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("GDK_BACKEND", "wayland")
hl.env("GTK_THEME", "adw-gtk3-dark")
-- Default terminal for apps honouring $TERMINAL; xdg-terminal-exec uses
-- ~/.config/xdg-terminals.list.
hl.env("TERMINAL", "kitty")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
hl.env("SDL_VIDEODRIVER", "wayland,x11")
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")
hl.env("XCURSOR_THEME", "Bibata-Modern-DarkRed")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-DarkRed")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("GTK_IM_MODULE", "simple")

-- Autostart -----------------------------------------------------------------
-- Hyprland has built-in XWayland, so there is no xwayland-satellite (unlike niri).
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
    hl.exec_cmd("noctalia")
    hl.exec_cmd("wl-paste --watch cliphist store")
    hl.exec_cmd("wl-clip-persist --clipboard regular")
end)

-- Look and feel + input -----------------------------------------------------
hl.config({
    general = {
        gaps_in  = 7,
        gaps_out = 14,
        -- Hyprland's tiling needs a focus cue, so a 1px active border. This
        -- crimson is the fallback until grogu has run; grogu.lua (loaded after
        -- this block) replaces it with the wallpaper's accent.
        border_size = 1,
        col = {
            active_border   = "rgba(b01624ff)",
            inactive_border = "rgba(00000000)",
        },
        resize_on_border = true,
        layout = "dwindle",
    },
    decoration = {
        rounding = 14,
        -- Translucent + frosted, like the niri session. firefox is forced
        -- opaque in the window rules. xray samples the wallpaper (cheap).
        active_opacity   = 0.72,
        inactive_opacity = 0.72,
        shadow = { enabled = true, range = 24, render_power = 3, color = 0xaa000000 },
        blur   = { enabled = true, size = 8, passes = 3, xray = true },
    },
    dwindle = {
        preserve_split = true,
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        focus_on_activate = true,
    },
    input = {
        kb_layout = "gb",
        repeat_delay = 300,
        repeat_rate = 50,
        follow_mouse = 1,
        accel_profile = "flat",
        sensitivity = 0,
        touchpad = {
            natural_scroll = true,
            tap_to_click = true,
            disable_while_typing = true,
        },
    },
    cursor = {
        no_hardware_cursors = false,
    },
    animations = {
        enabled = true,
    },
})

-- The wallpaper-driven active border, written by `grogu apply` on every
-- wallpaper change (see the hooks in .config/noctalia/config.toml). Generated
-- and gitignored, so loading it may fail: the crimson above then stays.
-- `require` finds it beside this file, as Hyprland's example config does.
pcall(require, "grogu")

-- Keybinds ------------------------------------------------------------------
local mod = "SUPER"

-- Core
hl.bind(mod .. " + Return",         hl.dsp.exec_cmd("kitty"))
hl.bind(mod .. " + SHIFT + Return", hl.dsp.exec_cmd("kitty --class=floating-term"))
hl.bind(mod .. " + D",              hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))
hl.bind(mod .. " + Space",          hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))
hl.bind(mod .. " + SHIFT + O",      hl.dsp.exec_cmd("$HOME/.local/bin/reaper")) -- start reaper + open it
hl.bind(mod .. " + Q",              hl.dsp.window.close())
hl.bind(mod .. " + SHIFT + E",      hl.dsp.exit())
hl.bind(mod .. " + SHIFT + C",      hl.dsp.exec_cmd("hyprctl reload"))

-- Window focus (H/J/K/L + arrows)
hl.bind(mod .. " + H",     hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + L",     hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + J",     hl.dsp.focus({ direction = "down" }))
hl.bind(mod .. " + K",     hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))
hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))

-- Mod + scroll -> switch workspace (niri scrolled columns; Hyprland workspaces)
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Window movement (directional)
hl.bind(mod .. " + SHIFT + H",     hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + L",     hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + J",     hl.dsp.window.move({ direction = "down" }))
hl.bind(mod .. " + SHIFT + K",     hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))
hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))

-- Size + fullscreen/maximize
hl.bind(mod .. " + minus",         hl.dsp.window.resize({ x = -100, y = 0, relative = true }))
hl.bind(mod .. " + equal",         hl.dsp.window.resize({ x = 100, y = 0, relative = true }))
hl.bind(mod .. " + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))
hl.bind(mod .. " + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))
hl.bind(mod .. " + F",             hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(mod .. " + SHIFT + F",     hl.dsp.window.fullscreen({ mode = "fullscreen" }))

-- Grouping (niri consume/expel ~ Hyprland groups)
hl.bind(mod .. " + bracketleft",  hl.dsp.group.toggle())
hl.bind(mod .. " + bracketright", hl.dsp.group.next())

-- Workspaces 1-9 (focus + move-to)
for i = 1, 9 do
    hl.bind(mod .. " + " .. i,         hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end
hl.bind(mod .. " + Tab", hl.dsp.focus({ workspace = "previous" }))

-- Monitors
hl.bind(mod .. " + CTRL + H",         hl.dsp.focus({ monitor = "l" }))
hl.bind(mod .. " + CTRL + L",         hl.dsp.focus({ monitor = "r" }))
hl.bind(mod .. " + SHIFT + CTRL + H", hl.dsp.window.move({ monitor = "l" }))
hl.bind(mod .. " + SHIFT + CTRL + L", hl.dsp.window.move({ monitor = "r" }))

-- Screenshots (grim + slurp; filename matches the niri session's)
-- mkdir first: niri creates the directory itself, grim just fails without it.
hl.bind("Print",             hl.dsp.exec_cmd([[mkdir -p "$HOME/Pictures/Screenshots" && grim -g "$(slurp)" "$HOME/Pictures/Screenshots/Screenshot-$(date +%Y-%m-%d-%H-%M-%S).png"]]))
hl.bind(mod .. " + Print",         hl.dsp.exec_cmd([[mkdir -p "$HOME/Pictures/Screenshots" && grim "$HOME/Pictures/Screenshots/Screenshot-$(date +%Y-%m-%d-%H-%M-%S).png"]]))
hl.bind(mod .. " + SHIFT + Print", hl.dsp.exec_cmd([[mkdir -p "$HOME/Pictures/Screenshots" && grim -g "$(slurp)" "$HOME/Pictures/Screenshots/Screenshot-$(date +%Y-%m-%d-%H-%M-%S).png"]]))

-- Media + brightness keys (work while locked / repeat)
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"),    { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),    { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),   { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })
-- Opens the Armoury Crate terminal app in a floating kitty, or closes it; rog-control-center without it.
hl.bind("XF86Launch1",           hl.dsp.exec_cmd("pkill -x armoury-crate || if [ -x ~/.cargo/bin/armoury-crate ]; then kitty --class=armoury-crate -e ~/.cargo/bin/armoury-crate; else rog-control-center --windowed; fi"))
-- The 2025 Flow Z13 sends KEY_PROG3 (XF86Launch3) for this button; other ROG laptops send Launch1.
hl.bind("XF86Launch3",           hl.dsp.exec_cmd("pkill -x armoury-crate || if [ -x ~/.cargo/bin/armoury-crate ]; then kitty --class=armoury-crate -e ~/.cargo/bin/armoury-crate; else rog-control-center --windowed; fi"))

-- Lock / power
hl.bind(mod .. " + Escape",  hl.dsp.exec_cmd("noctalia msg session lock"))
hl.bind(mod .. " + SHIFT + P", hl.dsp.dpms({ mode = "off" }))

-- Clipboard history picker (fuzzel over cliphist)
hl.bind(mod .. " + V", hl.dsp.exec_cmd([[sh -c 'f=$HOME/.cache/grogu/fuzzel.ini; [ -f "$f" ] || f=$HOME/.config/fuzzel/fuzzel.ini; cliphist list | fuzzel --config "$f" -d | cliphist decode | wl-copy']]))

-- Applications
hl.bind(mod .. " + B", hl.dsp.exec_cmd("firefox"))
hl.bind(mod .. " + E", hl.dsp.exec_cmd("thunar"))
hl.bind(mod .. " + N", hl.dsp.exec_cmd("kitty -e nvim"))
-- Telia (TUI coding agent) in a floating kitty; SUDO_ASKPASS lets its agent
-- run sudo without a tty (see the niri config for the full rationale).
hl.bind(mod .. " + T", hl.dsp.exec_cmd([[kitty --class=telia-float -e sh -c 'SUDO_ASKPASS=$HOME/.local/bin/sudo-askpass exec teleia']]))

-- Cybersecurity quick-launch
hl.bind(mod .. " + CTRL + W", hl.dsp.exec_cmd("kitty --class=wireshark-term -e sudo wireshark"))
hl.bind(mod .. " + CTRL + B", hl.dsp.exec_cmd("burpsuite"))
hl.bind(mod .. " + CTRL + M", hl.dsp.exec_cmd("kitty --class=metasploit -e msfconsole"))
hl.bind(mod .. " + CTRL + N", hl.dsp.exec_cmd([[kitty --class=nmap-term -e sh -c "echo '--- nmap ready ---' && zsh"]]))
hl.bind(mod .. " + CTRL + T", hl.dsp.exec_cmd("kitty --class=htop-term -e btop"))

-- AI / local LLM
hl.bind(mod .. " + CTRL + A", hl.dsp.exec_cmd("lm-studio"))

-- On-screen keyboard (convertible/tablet)
hl.bind(mod .. " + O", hl.dsp.exec_cmd("sh -c 'pkill -x wvkbd-mobintl || wvkbd-mobintl'"))

-- Noctalia shell toggles
hl.bind(mod .. " + S",         hl.dsp.exec_cmd("noctalia msg panel-toggle control-center"))
hl.bind(mod .. " + comma",     hl.dsp.exec_cmd("noctalia msg settings-toggle"))
hl.bind(mod .. " + W",         hl.dsp.exec_cmd("noctalia msg panel-toggle wallpaper"))
hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd("noctalia msg panel-toggle noctalia/mpvpaper:picker"))
hl.bind(mod .. " + R",         hl.dsp.exec_cmd("noctalia msg wallpaper-random"))

-- Mouse drag to move/resize floating windows
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Window rules --------------------------------------------------------------
-- firefox opaque (overrides the global 0.72 so page content renders cleanly).
hl.window_rule({ name = "firefox-opaque", match = { class = "^(firefox)$" }, opacity = "1.0 override" })
-- Float + size utility windows.
hl.window_rule({ name = "float-gnome-utils", match = { class = "^(org\\.gnome\\.(Calculator|Calendar|clocks))$" }, float = true, size = "400 500" })
hl.window_rule({ name = "float-pavucontrol", match = { class = "^(pavucontrol)$" }, float = true, size = "500 600" })
-- Telia floating panel (Mod+T): kitty --class=telia-float -e teleia.
hl.window_rule({ name = "telia-float", match = { class = "^(telia-float)$" }, float = true, size = "900 700" })
-- Floating terminal (Mod+Shift+Return): kitty --class=floating-term.
hl.window_rule({ name = "floating-term", match = { class = "^(floating-term)$" }, float = true, size = "900 600" })
-- Armoury Crate terminal app (the ROG key toggles it): a panel, not a tile.
hl.window_rule({ name = "armoury-crate-float", match = { class = "^(armoury-crate)$" }, float = true, size = "1100 720" })
-- Burp Suite opens maximized.
hl.window_rule({ name = "burp-maximize", match = { class = "^(burp-StartBurp)$" }, maximize = true })

-- Layer rules (Noctalia shell) ----------------------------------------------
-- Frost the launcher + noctalia overlay surfaces; ignore_alpha keeps the blur
-- out of fully-transparent pixels (rounded corners, gaps).
hl.layer_rule({ name = "launcher-blur", match = { namespace = "launcher" }, blur = true })
hl.layer_rule({ name = "noctalia-blur", match = { namespace = "^(noctalia-.*)$" }, blur = true, ignore_alpha = 0 })
