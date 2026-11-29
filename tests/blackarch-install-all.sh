#!/usr/bin/env bash
# =============================================================================
# tests/blackarch-install-all.sh -- the resilient BlackArch bulk installer
#
# blackarch-install-all runs `sudo pacman -Syu` then installs every BlackArch
# package on its own, so one broken package skips only itself. Its edges are
# what matter: the loop must continue past a failure (the whole point), the
# guards must fire off a BlackArch host, and the manual-step notes must print.
#
# Hermetic: fake pacman / sudo / blackarch-launchers on a PATH that holds
# nothing but those and the coreutils the script needs, with a HOME in a
# mktemp -d. Nothing real is synced, installed, or sudo'd.
#
# Usage: tests/blackarch-install-all.sh
# =============================================================================
set -euo pipefail

SUITE_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(cd -- "$SUITE_DIR/.." && pwd)"
SCRIPT="$REPO_ROOT/.local/bin/blackarch-install-all"
BASH_BIN="${BASH:-$(command -v bash)}"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/blackarch-install-all-test.XXXXXX")"
# shellcheck disable=SC2329  # invoked from the trap below
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

# The real tools the script (and the fake sudo's `exec bash`) reach.
REAL="$WORK/real"
mkdir -p "$REAL"
for t in sort cat bash; do
  ln -s "$(command -v "$t")" "$REAL/$t"
done

FAKES="$WORK/fakes"
mkdir -p "$FAKES"
# pacman: -Sqg prints a fixture group; -Syu is a no-op; -S logs the package and
# fails for the one named blackarch-broken (to prove the loop continues).
{
  printf '#!%s\n' "$BASH_BIN"
  cat <<'EOF'
case "$1" in
  -Sqg) cat "$PAC_SG" ;;
  -Syu) echo "[fake] synced + upgraded" ;;
  -S)   pkg=${*: -1}; echo "S $pkg" >>"$PAC_CALLS"; [ "$pkg" = blackarch-broken ] && exit 1; exit 0 ;;
  *)    exit 2 ;;
esac
EOF
} >"$FAKES/pacman"
# sudo just runs the rest (so the wrapped loop executes under the same fakes).
{ printf '#!%s\n' "$BASH_BIN"; printf 'exec "$@"\n'; } >"$FAKES/sudo"
# blackarch-launchers records that the refresh ran.
# shellcheck disable=SC2016  # $LAUNCH_LOG expands when the stand-in runs
{ printf '#!%s\n' "$BASH_BIN"; printf 'echo refreshed >>"$LAUNCH_LOG"\n'; } >"$FAKES/blackarch-launchers"
chmod +x "$FAKES"/*

PAC_SG="$WORK/sg"   # a dup proves the sort -u; blackarch-broken fails
printf '%s\n' blackarch-ok1 blackarch-ok2 blackarch-ok1 blackarch-broken >"$PAC_SG"
EMPTY_SG="$WORK/sg-empty"
: >"$EMPTY_SG"
PAC_CALLS="$WORK/calls"
LAUNCH_LOG="$WORK/launch"
export PAC_CALLS LAUNCH_LOG

# run_script [nopacman|emptysg] -> stdout+stderr on fd1; sets $rc
run_script() {
  local path="$FAKES:$REAL" sg="$PAC_SG"
  case "${1:-}" in
    nopacman) path="$REAL" ;;
    emptysg) sg="$EMPTY_SG" ;;
  esac
  : >"$PAC_CALLS"
  : >"$LAUNCH_LOG"
  env -i PATH="$path" HOME="$WORK/home" PAC_SG="$sg" \
    PAC_CALLS="$PAC_CALLS" LAUNCH_LOG="$LAUNCH_LOG" \
    "$BASH_BIN" "$SCRIPT" 2>&1
}

pass=0
fail=0
good() { pass=$((pass + 1)); }
bad() {
  fail=$((fail + 1))
  printf '  \033[31m✗\033[0m %s\n' "$1"
}
eq() { if [ "$1" = "$2" ]; then good; else bad "$3 (got '$1', want '$2')"; fi; }
has() { if printf '%s' "$1" | grep -qF -- "$2"; then good; else bad "missing '$2' $3"; fi; }
hasnt() { if printf '%s' "$1" | grep -qF -- "$2"; then bad "unexpected '$2' $3"; else good; fi; }

# ── Guard: no pacman ────────────────────────────────────────────────────────
out="$(run_script nopacman)" && rc=0 || rc=$?
eq "$rc" 1 "no-pacman guard should exit 1"
has "$out" "pacman not found" "on a non-Arch host"

# ── Guard: BlackArch repo absent (empty group) ──────────────────────────────
out="$(run_script emptysg)" && rc=0 || rc=$?
eq "$rc" 1 "empty-group guard should exit 1"
has "$out" "not configured" "when the repo is absent"

# ── Happy path: install the group, one package fails ────────────────────────
out="$(run_script)" && rc=0 || rc=$?
eq "$rc" 0 "the installer should exit 0"
# every unique package attempted (sort -u drops the dup: 3, not 4)
calls="$(sort "$PAC_CALLS")"
has "$calls" "S blackarch-ok1" "ok1 attempted"
has "$calls" "S blackarch-ok2" "ok2 attempted"
has "$calls" "S blackarch-broken" "the failing package still attempted"
eq "$(wc -l <"$PAC_CALLS")" 3 "exactly the 3 unique packages attempted"
# the loop continued past the failure: 2 ok, 1 skipped
has "$out" "2 installed/present, 1 skipped" "tally after one failure"
# the launcher refresh ran
if [ -s "$LAUNCH_LOG" ]; then good; else bad "blackarch-launchers was not refreshed"; fi
# the two manual-step notes printed
has "$out" "stepic" "stepic/anti-xss note"
has "$out" "sentrypeer" "sentrypeer note"

# ── Report ──────────────────────────────────────────────────────────────────
total=$((pass + fail))
if [ "$fail" -eq 0 ]; then
  printf 'blackarch-install-all: \033[32mall %d checks passed\033[0m\n' "$total"
else
  printf 'blackarch-install-all: \033[31m%d of %d checks FAILED\033[0m\n' "$fail" "$total"
  exit 1
fi
