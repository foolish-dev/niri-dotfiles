#!/usr/bin/env bash
# =============================================================================
# tests/blackarch-launchers.sh -- the BlackArch launcher-entry generator
#
# blackarch-launchers writes XDG .desktop entries into Noctalia's launcher: one
# installer per BlackArch group, one launch entry per *installed* BlackArch
# tool. Its edges are what matter -- only blackarch* groups, only installed
# tools with a real binary, a full wipe-and-rebuild each run, and a clean no-op
# off a BlackArch host -- so each is pinned here.
#
# Hermetic: the generator runs against a fake `pacman` on a PATH that holds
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

# The real tools the generator (and the fake pacman) call, and nothing else.
REAL="$WORK/real"
mkdir -p "$REAL"
for t in awk sort grep mkdir rm cat xargs; do
  ln -s "$(command -v "$t")" "$REAL/$t"
done

# Fake pacman: answers -Sg / -Qg / -Ql from fixture files named by env vars.
# Absolute bash shebang so it needs no bash on the generator's restricted PATH.
FAKES="$WORK/fakes"
mkdir -p "$FAKES"
{
  printf '#!%s\n' "$BASH_BIN"
  cat <<'EOF'
case "$1" in
  -Sg) cat "$PAC_SG" ;;
  -Qg) cat "$PAC_QG" ;;
  # -Ql takes one or many packages (the generator batches them); emit each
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
printf '%s\n' 'sqlmap /usr/bin/sqlmap'       >"$PAC_QL_DIR/sqlmap"
printf '%s\n' 'hashcat /usr/bin/hashcat'     >"$PAC_QL_DIR/hashcat"
printf '%s\n' 'burpsuite /usr/bin/burpsuite' >"$PAC_QL_DIR/burpsuite"
# autopsy has a binary but ships its own .desktop -> a GUI app, skipped.
printf '%s\n' 'autopsy /usr/sbin/autopsy' 'autopsy /usr/share/applications/autopsy.desktop' >"$PAC_QL_DIR/autopsy"
printf '%s\n' 'libghost /usr/lib/libghost.so' >"$PAC_QL_DIR/libghost"  # no binary

export PAC_SG PAC_QG PAC_QL_DIR

# run_gen <xdg_data_home> [pac_sg_override] [extra PATH-is-REAL-only flag]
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
grep_has() { if grep -qF -- "$2" "$1"; then good; else bad "'$2' missing from ${1##*/}"; fi; }

# ── Case 1: a normal run ────────────────────────────────────────────────────
X1="$WORK/x1"
run_gen "$X1"
OUT="$X1/applications/blackarch"
# installers: one per blackarch-* group; NOT the bare `blackarch` union group,
# NOT the non-blackarch groups
has "$OUT/blackarch-install-blackarch-scanner.desktop"
has "$OUT/blackarch-install-blackarch-webapp.desktop"
hasnt "$OUT/blackarch-install-blackarch.desktop"
hasnt "$OUT/blackarch-install-base.desktop"
hasnt "$OUT/blackarch-install-powerdevil.desktop"
# tools: installed CLI members with a binary and no .desktop of their own; not
# the GUI app (autopsy, ships its own .desktop), library-only, or non-blackarch
has "$OUT/blackarch-tool-nmap.desktop"
has "$OUT/blackarch-tool-sqlmap.desktop"
has "$OUT/blackarch-tool-burpsuite.desktop"
has "$OUT/blackarch-tool-hashcat.desktop"
hasnt "$OUT/blackarch-tool-autopsy.desktop"
hasnt "$OUT/blackarch-tool-libghost.desktop"
hasnt "$OUT/blackarch-tool-bash.desktop"
# exact tally: 2 installers + 4 tools
got="$(find "$OUT" -name '*.desktop' | wc -l)"
if [ "$got" -eq 6 ]; then good; else bad "expected 6 .desktop files, got $got"; fi
# content
grep_has "$OUT/blackarch-install-blackarch-scanner.desktop" \
  "Exec=ghostty --wait-after-command=true -e sudo pacman -S blackarch-scanner"
# installers cluster in the Settings section, separate from the tools
grep_has "$OUT/blackarch-install-blackarch-scanner.desktop" "Categories=Settings;Security;"
grep_has "$OUT/blackarch-tool-nmap.desktop" "Exec=ghostty --wait-after-command=true -e nmap"
grep_has "$OUT/blackarch-tool-nmap.desktop" "Type=Application"
# category mapping (balanced so no section swamps the launcher): scanner ->
# Network, webapp -> Development, cracker -> System; the section token is placed
# first so Noctalia sections the tool there
grep_has "$OUT/blackarch-tool-nmap.desktop" "Categories=Network;Security;"
grep_has "$OUT/blackarch-tool-sqlmap.desktop" "Categories=Development;Security;"
grep_has "$OUT/blackarch-tool-hashcat.desktop" "Categories=System;Security;"
# the bare `blackarch` union group is noise: nmap is tagged scanner, not "all"
grep_has "$OUT/blackarch-tool-nmap.desktop" "Comment=BlackArch: scanner"

# ── Case 2: regeneration wipes withdrawn entries ────────────────────────────
touch "$OUT/blackarch-tool-zombie.desktop"
run_gen "$X1"
hasnt "$OUT/blackarch-tool-zombie.desktop"
has "$OUT/blackarch-tool-nmap.desktop"

# ── Case 3: no blackarch groups ⇒ the output dir is removed ──────────────────
X3="$WORK/x3"
mkdir -p "$X3/applications/blackarch"
touch "$X3/applications/blackarch/stale.desktop"
SG_NOBA="$WORK/sg-noba"
printf '%s\n' base powerdevil >"$SG_NOBA"
run_gen "$X3" "$SG_NOBA"
hasnt "$X3/applications/blackarch"

# ── Case 4: no pacman ⇒ clean no-op, output dir removed ──────────────────────
X4="$WORK/x4"
mkdir -p "$X4/applications/blackarch"
touch "$X4/applications/blackarch/stale.desktop"
run_gen "$X4" "$PAC_SG" nopacman
hasnt "$X4/applications/blackarch"

# ── Report ──────────────────────────────────────────────────────────────────
total=$((pass + fail))
if [ "$fail" -eq 0 ]; then
  printf 'blackarch-launchers: \033[32mall %d checks passed\033[0m\n' "$total"
else
  printf 'blackarch-launchers: \033[31m%d of %d checks FAILED\033[0m\n' "$fail" "$total"
  exit 1
fi
