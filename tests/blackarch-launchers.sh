#!/usr/bin/env bash
# =============================================================================
# tests/blackarch-launchers.sh -- the BlackArch tool-index builder
#
# blackarch-launchers writes the cache the /ba launcher provider reads:
# blackarch/tools.tsv, one "<tool><TAB><groups><TAB><binary>" line per installed
# BlackArch CLI tool. Its edges are what matter -- only blackarch* groups, only
# installed tools with a real binary (GUI apps and library-only packages
# excluded), the namesake binary preferred, a full rebuild each run, the
# artefacts of the old designs (the scatter dir and the single .desktop entry)
# always cleared, and a clean no-op off a BlackArch host -- so each is pinned.
#
# Hermetic: the builder runs against a fake `pacman` on a PATH that holds
# nothing but that fake and the coreutils it needs, with a HOME and
# XDG_DATA_HOME inside a mktemp -d. It never reads the real package set, writes
# outside the temp tree, or launches anything.
#
# Usage: tests/blackarch-launchers.sh
# =============================================================================
set -euo pipefail

SUITE_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(cd -- "$SUITE_DIR/.." && pwd)"
GEN="$REPO_ROOT/.local/bin/blackarch-launchers"
BASH_BIN="${BASH:-$(command -v bash)}"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/blackarch-launchers-test.XXXXXX")"
# shellcheck disable=SC2329  # invoked from the trap below
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

# The real tools the builder (and the fake pacman) call, and nothing else.
REAL="$WORK/real"
mkdir -p "$REAL"
for t in awk sort grep mkdir rm cat xargs; do
  ln -s "$(command -v "$t")" "$REAL/$t"
done

# Fake pacman: answers -Sg / -Qg / -Ql from fixture files named by env vars.
# Absolute bash shebang so it needs no bash on the builder's restricted PATH.
FAKES="$WORK/fakes"
mkdir -p "$FAKES"
{
  printf '#!%s\n' "$BASH_BIN"
  cat <<'EOF'
case "$1" in
  -Sg) cat "$PAC_SG" ;;
  -Qg) cat "$PAC_QG" ;;
  # -Ql takes one or many packages (the builder batches them); emit each
  # package's "pkg /path" fixture, like real pacman -Ql over several targets.
  -Ql) shift; for p in "$@"; do cat "$PAC_QL_DIR/$p" 2>/dev/null || true; done ;;
  *)   exit 2 ;;
esac
EOF
} >"$FAKES/pacman"
chmod +x "$FAKES/pacman"

# Fixtures. -Sg lists group names (blackarch* kept, the rest dropped); -Qg lists
# "group package" for installed members; -Ql lists "package /path" per package.
PAC_SG="$WORK/sg"
printf '%s\n' base blackarch blackarch-scanner blackarch-webapp powerdevil >"$PAC_SG"

PAC_QG="$WORK/qg"
cat >"$PAC_QG" <<'EOF'
base bash
blackarch-scanner nmap
blackarch nmap
blackarch-webapp sqlmap
blackarch-webapp burpsuite
blackarch-cracker hashcat
blackarch-forensic autopsy
blackarch-crypto libghost
EOF

PAC_QL_DIR="$WORK/ql"
mkdir -p "$PAC_QL_DIR"
printf '%s\n' 'nmap /usr/bin/nmap' 'nmap /usr/share/man/man1/nmap.1.gz' >"$PAC_QL_DIR/nmap"
printf '%s\n' 'sqlmap /usr/bin/sqlmap' >"$PAC_QL_DIR/sqlmap"
printf '%s\n' 'hashcat /usr/bin/hashcat' >"$PAC_QL_DIR/hashcat"
printf '%s\n' 'burpsuite /usr/bin/burpsuite' >"$PAC_QL_DIR/burpsuite"
# autopsy has a binary but ships its own .desktop -> a GUI app, skipped.
printf '%s\n' 'autopsy /usr/sbin/autopsy' 'autopsy /usr/share/applications/autopsy.desktop' >"$PAC_QL_DIR/autopsy"
printf '%s\n' 'libghost /usr/lib/libghost.so' >"$PAC_QL_DIR/libghost" # no binary

export PAC_SG PAC_QG PAC_QL_DIR

# run_gen <xdg_data_home> [pac_sg_override] [nopacman]
run_gen() {
  local xdg="$1" sg="${2:-$PAC_SG}" path="$FAKES:$REAL"
  [ "${3:-}" = "nopacman" ] && path="$REAL"
  env -i PATH="$path" HOME="$WORK/home" XDG_DATA_HOME="$xdg" \
    PAC_SG="$sg" PAC_QG="$PAC_QG" PAC_QL_DIR="$PAC_QL_DIR" \
    "$BASH_BIN" "$GEN" --quiet
}

pass=0
fail=0
good() { pass=$((pass + 1)); }
bad() {
  fail=$((fail + 1))
  printf '  \033[31m✗\033[0m %s\n' "$1"
}
has() { if [ -f "$1" ]; then good; else bad "expected file: ${1##*/}"; fi; }
hasnt() { if [ ! -e "$1" ]; then good; else bad "unexpected: ${1##*/}"; fi; }
# a full tab-separated cache line is present
line_has() { if grep -qxF -- "$2" "$1"; then good; else bad "cache line missing: $2"; fi; }
line_hasnt() {
  if grep -qF -- "$2" "$1"; then bad "unexpected cache entry: $2"; else good; fi
}

TAB=$'\t'

# ── Case 1: a normal run ────────────────────────────────────────────────────
X1="$WORK/x1"
# artefacts of the old designs must be cleared: the scatter dir AND the single
# .desktop entry that the dmenu era wrote.
mkdir -p "$X1/applications/blackarch"
touch "$X1/applications/blackarch/blackarch-tool-zombie.desktop"
touch "$X1/applications/blackarch.desktop"
run_gen "$X1"
CACHE="$X1/blackarch/tools.tsv"
# no launcher entries are written any more -- the provider supersedes them
hasnt "$X1/applications/blackarch"
hasnt "$X1/applications/blackarch.desktop"
# the cache: installed CLI members with a binary, tagged with their group(s)
has "$CACHE"
line_has "$CACHE" "nmap${TAB}scanner${TAB}nmap"
line_has "$CACHE" "sqlmap${TAB}webapp${TAB}sqlmap"
line_has "$CACHE" "burpsuite${TAB}webapp${TAB}burpsuite"
line_has "$CACHE" "hashcat${TAB}cracker${TAB}hashcat"
# not the GUI app (ships its own .desktop), the library-only pkg, or non-blackarch
line_hasnt "$CACHE" "autopsy"
line_hasnt "$CACHE" "libghost"
line_hasnt "$CACHE" "bash"
# exact tally: 4 tools
got="$(wc -l <"$CACHE")"
if [ "$got" -eq 4 ]; then good; else bad "expected 4 cache lines, got $got"; fi

# ── Case 2: regeneration wipes a withdrawn tool from the cache ───────────────
printf 'zombie\tscanner\tzombie\n' >>"$CACHE"
run_gen "$X1"
line_hasnt "$CACHE" "zombie"
line_has "$CACHE" "nmap${TAB}scanner${TAB}nmap"

# ── Case 3: no blackarch groups ⇒ cache removed ──────────────────────────────
X3="$WORK/x3"
mkdir -p "$X3/blackarch"
touch "$X3/blackarch/tools.tsv"
SG_NOBA="$WORK/sg-noba"
printf '%s\n' base powerdevil >"$SG_NOBA"
run_gen "$X3" "$SG_NOBA"
hasnt "$X3/blackarch"

# ── Case 4: no pacman ⇒ clean no-op, cache removed ───────────────────────────
X4="$WORK/x4"
mkdir -p "$X4/blackarch"
touch "$X4/blackarch/tools.tsv"
run_gen "$X4" "$PAC_SG" nopacman
hasnt "$X4/blackarch"

# ── Report ──────────────────────────────────────────────────────────────────
total=$((pass + fail))
if [ "$fail" -eq 0 ]; then
  printf 'blackarch-launchers: \033[32mall %d checks passed\033[0m\n' "$total"
else
  printf 'blackarch-launchers: \033[31m%d of %d checks FAILED\033[0m\n' "$fail" "$total"
  exit 1
fi
