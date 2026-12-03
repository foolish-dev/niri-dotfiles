#!/usr/bin/env bash
# =============================================================================
# docs/gen-shots.sh -- recapture the README screenshots (docs/shots/*.png).
#
# Companion to gen-banner.sh, but these are real captures, not a rendered SVG,
# so they need a live niri session and a human to arrange each window. For every
# shot the script opens the app in the right state, waits for you to arrange it,
# then lets you drag the capture region with slurp (the desktop shot is
# full-screen). It overwrites docs/shots/*.png but does NOT commit -- review the
# PNGs, then commit (or tell Claude to).
#
# Under Hyprland the five terminal shots (fastfetch, lazygit, terminal, nvim,
# tmux) need no human: each opens in a floating 800x500 kitty whose geometry
# hyprctl reports, so grim captures it unattended. `--auto` takes only those
# and skips the three that need arranging (desktop, launcher, blackarch).
#
# Needs: grim + slurp (installed below if missing), a running niri or Hyprland
# session, and the apps the shots show (kitty, fastfetch, lazygit, nvim, tmux,
# btop, eza).
# Usage: docs/gen-shots.sh [--auto]
# =============================================================================
set -uo pipefail
cd -- "$(dirname -- "$0")/.." || exit 1
REPO="$PWD"
SHOTS="$REPO/docs/shots"
mkdir -p "$SHOTS"

for tool in grim slurp; do
  command -v "$tool" >/dev/null 2>&1 || sudo pacman -S --needed --noconfirm "$tool"
done

SHOT_PID=""

AUTO_ONLY=0
[ "${1:-}" = "--auto" ] && AUTO_ONLY=1
HYPR=0
if hyprctl version >/dev/null 2>&1; then
  HYPR=1
  # Float the shot windows at a fixed size. A runtime rule: it lasts until the
  # next config reload, and the tracked config stays free of docs tooling.
  hyprctl dispatch 'function() hl.window_rule({ name = "readme-shots", match = { class = "^(shot-.*)$" }, float = true, size = "800 500" }) end' >/dev/null
elif [ "$AUTO_ONLY" = 1 ]; then
  echo "--auto needs a running Hyprland session (hyprctl reports the window geometry)" >&2
  exit 1
fi

# btop for the tmux shot: CPU and memory only. Its process list and network box
# would publish what is running here and this machine's LAN address.
BTOP_CONF="$(mktemp)"
trap 'rm -f "$BTOP_CONF"' EXIT
printf 'color_theme = "grogu"\ntheme_background = False\nshown_boxes = "cpu mem"\n' >"$BTOP_CONF"

pause() { read -r -p "    arrange it, then Enter to capture (Esc during slurp cancels)... " _; }

capture_region() { # <name> [settle-seconds]
  if [ "$HYPR" = 1 ] && [ -n "$SHOT_PID" ]; then
    sleep "${2:-3}"
    local geo
    geo=$(hyprctl clients -j | jq -r --arg c "shot-$1" \
      '.[] | select(.class == $c) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' | head -1)
    if [ -n "$geo" ] && grim -g "$geo" "$SHOTS/$1.png"; then
      echo "    -> wrote docs/shots/$1.png"
    else
      echo "    -> skipped $1 (no shot-$1 window found)"
    fi
    return
  fi
  pause
  if grim -g "$(slurp)" "$SHOTS/$1.png"; then
    echo "    -> wrote docs/shots/$1.png"
  else
    echo "    -> skipped $1 (cancelled)"
  fi
}

spawn() { # <class> <cmd...>
  local class="$1"
  shift
  kitty "--class=$class" -o "font_size=${FONT_SIZE:-8.5}" -e "$@" &
  SHOT_PID=$!
  sleep 1
}

close_shot() {
  [ -n "$SHOT_PID" ] && kill "$SHOT_PID" 2>/dev/null
  SHOT_PID=""
}

echo "=== Recapturing README screenshots into docs/shots/ ==="
echo "    Each step opens an app; press Enter when it's ready, then drag the region."
echo

if [ "$AUTO_ONLY" = 0 ]; then
  echo "[1/8] desktop -- the Noctalia bar over the crimson wallpaper (full screen)"
  echo "    close/minimise focused windows so only the bar + wallpaper show"
  pause
  grim "$SHOTS/desktop.png" && echo "    -> wrote docs/shots/desktop.png"
  echo
fi

echo "[2/8] fastfetch -- the logo + system specs"
FONT_SIZE=12 spawn shot-fastfetch sh -c 'fastfetch; exec zsh'
capture_region fastfetch
close_shot
echo

if [ "$AUTO_ONLY" = 0 ]; then
  echo "[3/8] launcher -- Noctalia launcher listing BlackArch tools"
  noctalia msg panel-toggle launcher 2>/dev/null || true
  echo "    type a tool name (e.g. 'nmap') so BlackArch entries show"
  capture_region launcher
  noctalia msg panel-toggle launcher 2>/dev/null || true
  echo
fi

echo "[4/8] lazygit -- the themed git UI in this repo"
spawn shot-lazygit sh -c "cd '$REPO' && lazygit"
capture_region lazygit
close_shot
echo

echo "[5/8] terminal -- eza listing + git log graph"
spawn shot-terminal sh -c "cd '$REPO' && eza -la --icons --git; echo; git -c color.ui=always --no-pager log --oneline --graph -8; sleep 600"
capture_region terminal
close_shot
echo

echo "[6/8] nvim -- file tree + init.lua, grogu-themed"
FONT_SIZE=9 spawn shot-nvim sh -c "cd '$REPO' && nvim .config/nvim/init.lua -c 'Neotree show'"
capture_region nvim 8
close_shot
echo

echo "[7/8] tmux -- btop over eza + git log, with the crimson status + RAM bar"
tmux kill-session -t shots 2>/dev/null
FONT_SIZE=7 spawn shot-tmux sh -c "
  cd '$REPO'
  tmux new-session -d -s shots -x 138 -y 40 'btop -c $BTOP_CONF'
  tmux split-window -v -l 8 -t shots 'eza -la --icons --git | tail -7; sleep 600'
  tmux split-window -h -t shots 'git -c color.ui=always --no-pager log --oneline --graph -7; sleep 600'
  tmux select-pane -t shots.0
  tmux attach -t shots
"
capture_region tmux 8
close_shot
tmux kill-session -t shots 2>/dev/null || true
echo

if [ "$AUTO_ONLY" = 0 ]; then
  echo "[8/8] blackarch -- the /ba launcher category: installed BlackArch tools + group chips"
  noctalia msg panel-toggle launcher 2>/dev/null || true
  echo "    type '/ba' so the BlackArch category and its group-filter chips show"
  capture_region blackarch
  noctalia msg panel-toggle launcher 2>/dev/null || true
  echo
fi

echo "=== Done. Review docs/shots/*.png. ==="
echo "    Happy with them? Tell Claude to commit, or: git add docs/shots && git commit"
