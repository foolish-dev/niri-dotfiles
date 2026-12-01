#!/usr/bin/env bash
# =============================================================================
# tests/blackarch-menu.sh -- the BlackArch grouped picker (--dump mode)
#
# blackarch-menu reads blackarch-launchers' cache (blackarch/tools.tsv) and, in
# the launcher, shows every installed tool as "<group>/<tool>" in fuzzel plus an
# "install a group" entry. Its `--dump` mode prints exactly those menu lines and
# invokes nothing -- no fuzzel, no ghostty, no pacman -- so the lines it would
# show, their order, the primary-group derivation and the empty-cache case are
# all pinned here without a display.
#
# Hermetic: run on a PATH that holds only awk/sort (no pacman, fuzzel or ghostty
# exist on it, proving --dump never reaches them), HOME/XDG_DATA_HOME in a
# mktemp -d, cache seeded directly.
#
# Usage: tests/blackarch-menu.sh
# =============================================================================
set -euo pipefail

SUITE_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(cd -- "$SUITE_DIR/.." && pwd)"
MENU="$REPO_ROOT/.local/bin/blackarch-menu"
BASH_BIN="${BASH:-$(command -v bash)}"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/blackarch-menu-test.XXXXXX")"
# shellcheck disable=SC2329  # invoked from the trap below
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

# A deliberately bare PATH: awk and sort only. pacman/fuzzel/ghostty are absent,
# so if --dump reached for any of them the run would fail.
REAL="$WORK/real"
mkdir -p "$REAL"
for t in awk sort; do ln -s "$(command -v "$t")" "$REAL/$t"; done

TAB=$'\t'
INSTALL_LABEL='＋ Install a BlackArch group…'

run_menu() { # <xdg_data_home>
  env -i PATH="$REAL" HOME="$WORK/home" XDG_DATA_HOME="$1" "$BASH_BIN" "$MENU" --dump
}

pass=0
fail=0
good() { pass=$((pass + 1)); }
bad() {
  fail=$((fail + 1))
  printf '  \033[31m✗\033[0m %s\n' "$1"
}
out_has() { if printf '%s\n' "$1" | grep -qxF -- "$2"; then good; else bad "missing line: $2"; fi; }
out_hasnt() { if printf '%s\n' "$1" | grep -qF -- "$2"; then bad "unexpected: $2"; else good; fi; }

# ── Case 1: a seeded cache ───────────────────────────────────────────────────
X1="$WORK/x1"
mkdir -p "$X1/blackarch"
CACHE="$X1/blackarch/tools.tsv"
{
  printf 'nmap%sscanner%snmap\n' "$TAB" "$TAB"
  printf 'sqlmap%swebapp,exploitation%ssqlmap\n' "$TAB" "$TAB"
  printf 'thc-hydra%scracker%shydra\n' "$TAB" "$TAB"
} >"$CACHE"
OUT1="$(run_menu "$X1")"

# the install affordance is first
first="$(printf '%s\n' "$OUT1" | head -n1)"
if [ "$first" = "$INSTALL_LABEL" ]; then good; else bad "install entry not first (got: $first)"; fi
# one "<primary-group>/<tool>" line per tool; the tool (pkg) name is shown, not
# its binary (thc-hydra, not hydra), and the primary group is the first of the
# comma list (webapp, not webapp,exploitation)
out_has "$OUT1" "scanner/nmap"
out_has "$OUT1" "webapp/sqlmap"
out_has "$OUT1" "cracker/thc-hydra"
out_hasnt "$OUT1" "webapp,exploitation/sqlmap"
out_hasnt "$OUT1" "cracker/hydra"
# sorted so each group clusters: cracker < scanner < webapp
order="$(printf '%s\n' "$OUT1" | tail -n +2)"
if [ "$order" = "$(printf 'cracker/thc-hydra\nscanner/nmap\nwebapp/sqlmap')" ]; then
  good
else
  bad "tool lines not grouped/sorted:"$'\n'"$order"
fi
# exactly the install line + 3 tools
got="$(printf '%s\n' "$OUT1" | wc -l)"
if [ "$got" -eq 4 ]; then good; else bad "expected 4 menu lines, got $got"; fi

# ── Case 2: no cache ⇒ just the install affordance, no crash ──────────────────
X2="$WORK/x2"
mkdir -p "$X2"
OUT2="$(run_menu "$X2")"
if [ "$OUT2" = "$INSTALL_LABEL" ]; then good; else bad "empty-cache menu should be only the install entry (got: $OUT2)"; fi

# ── Report ──────────────────────────────────────────────────────────────────
total=$((pass + fail))
if [ "$fail" -eq 0 ]; then
  printf 'blackarch-menu: \033[32mall %d checks passed\033[0m\n' "$total"
else
  printf 'blackarch-menu: \033[31m%d of %d checks FAILED\033[0m\n' "$fail" "$total"
  exit 1
fi
