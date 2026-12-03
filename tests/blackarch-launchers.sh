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

# Fake pacman: answers -Sg / -Sgg / -Qq / -Ql from fixture files named by env vars.
# Absolute bash shebang so it needs no bash on the builder's restricted PATH.
FAKES="$WORK/fakes"
mkdir -p "$FAKES"
{
  printf '#!%s\n' "$BASH_BIN"
  cat <<'EOF'
case "$1" in
  -Sg) cat "$PAC_SG" ;;
  -Sgg) cat "$PAC_SGG" ;;
  -Qq) cat "$PAC_QQ" ;;
  # -Ql takes one or many packages (the builder batches them); emit each
  # package's "pkg /path" fixture, like real pacman -Ql over several targets.
  -Ql) shift; for p in "$@"; do cat "$PAC_QL_DIR/$p" 2>/dev/null || true; done ;;
  *)   exit 2 ;;
esac
EOF
} >"$FAKES/pacman"
chmod +x "$FAKES/pacman"

# A fake `plasmashell`, added to PATH only for the KDE case, so `command -v
# plasmashell` makes the builder emit the Kickoff menu.
KDEBIN="$WORK/kde"
mkdir -p "$KDEBIN"
printf '#!%s\nexit 0\n' "$BASH_BIN" >"$KDEBIN/plasmashell"
chmod +x "$KDEBIN/plasmashell"

# Fixtures. -Sg lists group names (blackarch* kept, the rest dropped); -Sgg
# lists "group package" for every member in the repo database; -Qq lists what
# is installed; -Ql lists "package /path" per package.
PAC_SG="$WORK/sg"
printf '%s\n' base blackarch blackarch-scanner blackarch-webapp powerdevil >"$PAC_SG"

PAC_SGG="$WORK/sgg"
cat >"$PAC_SGG" <<'EOF'
base bash
blackarch-scanner nmap
blackarch nmap
blackarch-webapp sqlmap
blackarch-webapp burpsuite
blackarch-cracker hashcat
blackarch-forensic autopsy
blackarch-crypto libghost
blackarch-recon notinstalled
blackarch-misc deadlink
blackarch-misc noexec
EOF

# Installed: every group member above but `notinstalled`, plus metasploit,
# which is in no BlackArch group and comes in through EXTRA_TOOLS.
PAC_QQ="$WORK/qq"
printf '%s\n' bash nmap sqlmap burpsuite hashcat autopsy libghost deadlink noexec metasploit >"$PAC_QQ"

PAC_QL_DIR="$WORK/ql"
mkdir -p "$PAC_QL_DIR"
printf '%s\n' 'nmap /usr/bin/nmap' 'nmap /usr/share/man/man1/nmap.1.gz' >"$PAC_QL_DIR/nmap"
printf '%s\n' 'sqlmap /usr/bin/sqlmap' >"$PAC_QL_DIR/sqlmap"
printf '%s\n' 'hashcat /usr/bin/hashcat' >"$PAC_QL_DIR/hashcat"
printf '%s\n' 'burpsuite /usr/bin/burpsuite' >"$PAC_QL_DIR/burpsuite"
# autopsy has a binary but ships its own .desktop -> a GUI app, skipped.
printf '%s\n' 'autopsy /usr/sbin/autopsy' 'autopsy /usr/share/applications/autopsy.desktop' >"$PAC_QL_DIR/autopsy"
printf '%s\n' 'libghost /usr/lib/libghost.so' >"$PAC_QL_DIR/libghost" # no binary
printf '%s\n' 'notinstalled /usr/bin/notinstalled' >"$PAC_QL_DIR/notinstalled"
# two packaging faults BlackArch really ships: a dangling symlink, and a file
# without the execute bit. Neither can be launched, so neither is listed.
printf '%s\n' 'deadlink /usr/bin/deadlink' >"$PAC_QL_DIR/deadlink"
printf '%s\n' 'noexec /usr/bin/noexec' >"$PAC_QL_DIR/noexec"
# metasploit's first binary is not its main command; EXTRA_TOOLS names it.
printf '%s\n' 'metasploit /usr/bin/msf-json-rpc.ru' 'metasploit /usr/bin/msfconsole' >"$PAC_QL_DIR/metasploit"

# The filesystem those paths are checked against (BLACKARCH_ROOT).
ROOT="$WORK/root"
mkdir -p "$ROOT/usr/bin" "$ROOT/usr/sbin"
for b in nmap sqlmap hashcat burpsuite msf-json-rpc.ru msfconsole notinstalled; do
  printf '#!/bin/sh\n' >"$ROOT/usr/bin/$b"
  chmod +x "$ROOT/usr/bin/$b"
done
printf '#!/bin/sh\n' >"$ROOT/usr/sbin/autopsy"
chmod +x "$ROOT/usr/sbin/autopsy"
ln -s /nonexistent/target "$ROOT/usr/bin/deadlink"
printf '#!/bin/sh\n' >"$ROOT/usr/bin/noexec"

export PAC_SG PAC_SGG PAC_QQ PAC_QL_DIR

# run_gen <xdg_data_home> [pac_sg_override] [nopacman|kde]
run_gen() {
  local xdg="$1" sg="${2:-$PAC_SG}" mode="${3:-}" path="$FAKES:$REAL"
  [ "$mode" = "nopacman" ] && path="$REAL"
  [ "$mode" = "kde" ] && path="$KDEBIN:$FAKES:$REAL"
  env -i PATH="$path" HOME="$WORK/home" XDG_DATA_HOME="$xdg" \
    PAC_SG="$sg" PAC_SGG="$PAC_SGG" PAC_QQ="$PAC_QQ" PAC_QL_DIR="$PAC_QL_DIR" \
    BLACKARCH_ROOT="$ROOT" \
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
# a file exists and contains a substring
file_has() {
  if [ -f "$1" ] && grep -qF -- "$2" "$1"; then good; else bad "missing in ${1##*/}: $2"; fi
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
# a member of a group that is not installed is not a tool here
line_hasnt "$CACHE" "notinstalled"
# a binary that cannot be run -- dangling symlink, no execute bit -- is left out
line_hasnt "$CACHE" "deadlink"
line_hasnt "$CACHE" "noexec"
# an Arch-repo tool in no BlackArch group comes in through EXTRA_TOOLS, under
# its BlackArch category and with its main command, not its first binary
line_has "$CACHE" "metasploit${TAB}exploitation${TAB}msfconsole"
# ...but a tool that IS a group member keeps the repo's groups, not the table's
line_hasnt "$CACHE" "nmap${TAB}scanner,networking"
# exact tally: 5 tools
got="$(wc -l <"$CACHE")"
if [ "$got" -eq 5 ]; then good; else bad "expected 5 cache lines, got $got"; fi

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

# ── Case 5: KDE Plasma host ⇒ an isolated, categorised Kickoff menu ──────────
X5="$WORK/x5"
MENU="$WORK/home/.config/menus/applications-merged/thanatos-blackarch.menu"
run_gen "$X5" "$PAC_SG" kde
# the menu file, the top directory, and a per-group directory
has "$MENU"
has "$X5/blackarch/desktop-directories/blackarch.directory"
has "$X5/blackarch/desktop-directories/blackarch-scanner.directory"
# one .desktop per tool, in the ISOLATED dir (not ~/.local/share/applications)
has "$X5/blackarch/applications/nmap.desktop"
hasnt "$X5/applications/blackarch"
# the entry is tagged with its group's X-BlackArch category and run in a terminal
file_has "$X5/blackarch/applications/nmap.desktop" "Categories=X-BlackArch-scanner;"
file_has "$X5/blackarch/applications/nmap.desktop" "Exec=kitty --hold -e nmap"
file_has "$X5/blackarch/applications/sqlmap.desktop" "X-BlackArch-webapp;"
# the menu pulls the isolated AppDir in and includes the group by category
file_has "$MENU" "<AppDir>$X5/blackarch/applications</AppDir>"
file_has "$MENU" "<Category>X-BlackArch-scanner</Category>"

# ── Case 6: Plasma gone ⇒ the KDE menu is cleaned, the cache stays ───────────
run_gen "$X5"
hasnt "$MENU"
hasnt "$X5/blackarch/applications"
has "$X5/blackarch/tools.tsv"

# ── Report ──────────────────────────────────────────────────────────────────
total=$((pass + fail))
if [ "$fail" -eq 0 ]; then
  printf 'blackarch-launchers: \033[32mall %d checks passed\033[0m\n' "$total"
else
  printf 'blackarch-launchers: \033[31m%d of %d checks FAILED\033[0m\n' "$fail" "$total"
  exit 1
fi
