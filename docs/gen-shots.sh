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
# Needs: grim + slurp (installed below if missing), a running niri session, and
# the apps the shots show (ghostty, fastfetch, lazygit, nvim, tmux, btop, eza).
# Usage: docs/gen-shots.sh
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

pause() { read -r -p "    arrange it, then Enter to capture (Esc during slurp cancels)... " _; }

capture_region() { # <name>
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
  ghostty "--class=$class" -e "$@" &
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

echo "[1/8] desktop -- the Noctalia bar over the crimson wallpaper (full screen)"
echo "    close/minimise focused windows so only the bar + wallpaper show"
pause
grim "$SHOTS/desktop.png" && echo "    -> wrote docs/shots/desktop.png"
echo

echo "[2/8] fastfetch -- the logo + system specs"
spawn shot-fastfetch sh -c 'fastfetch; exec zsh'
capture_region fastfetch
close_shot
echo

echo "[3/8] launcher -- Noctalia launcher listing BlackArch tools"
noctalia msg panel-toggle launcher 2>/dev/null || true
echo "    type a tool name (e.g. 'nmap') so BlackArch entries show"
capture_region launcher
noctalia msg panel-toggle launcher 2>/dev/null || true
echo

echo "[4/8] lazygit -- the themed git UI in this repo"
spawn shot-lazygit sh -c "cd '$REPO' && lazygit"
capture_region lazygit
close_shot
echo

echo "[5/8] terminal -- eza listing + git log graph"
spawn shot-term sh -c "cd '$REPO' && eza -la --icons --git; echo; git -c color.ui=always log --oneline --graph -15; exec zsh"
capture_region terminal
close_shot
echo

echo "[6/8] nvim -- file tree + init.lua, grogu-themed"
spawn shot-nvim sh -c "cd '$REPO' && nvim .config/nvim/init.lua"
echo "    open the file-tree sidebar (your NvimTree/neo-tree mapping) if it is not"
capture_region nvim
close_shot
echo

echo "[7/8] tmux -- btop + eza + git log split, with the crimson status + RAM bar"
ghostty --class=shot-tmux -e sh -c "
  cd '$REPO'
  tmux kill-session -t shots 2>/dev/null
  tmux new-session -d -s shots
  tmux send-keys -t shots 'btop' C-m
  tmux split-window -h -t shots 'eza -la --icons --git; exec zsh'
  tmux split-window -v -t shots 'git -c color.ui=always log --oneline --graph -20; exec zsh'
  tmux select-pane -t shots.0
  tmux attach -t shots
" &
SHOT_PID=$!
sleep 1
capture_region tmux
close_shot
tmux kill-session -t shots 2>/dev/null || true
echo

echo "[8/8] blackarch -- the /ba launcher category: installed BlackArch tools + group chips"
noctalia msg panel-toggle launcher 2>/dev/null || true
echo "    type '/ba' so the BlackArch category and its group-filter chips show"
capture_region blackarch
noctalia msg panel-toggle launcher 2>/dev/null || true
echo

echo "=== Done. Review docs/shots/*.png. ==="
echo "    Happy with them? Tell Claude to commit, or: git add docs/shots && git commit"
