#!/usr/bin/env bash
# =============================================================================
# tests/readme-counts.sh -- keep the README's advertised tallies honest
#
# The README leads with exact counts ("34 LSPs", "21 formatters/linters",
# "4 DAP adapters") and the Neovim config is their only source of truth. On
# 2026-11-28 the LSP count had silently drifted to "35" after a server was
# dropped from `ensure_installed`, because nothing tied the prose to the list.
# This pins each count to the list it describes, so dropping or adding one
# fails CI until the README is updated to match.
#
# Scope: only the three counts that come from a single explicit list, so the
# check is exact with no false positives. The "102 plugins" figure is left
# unguarded on purpose -- lazy.nvim specs mix bare strings, inline tables and
# repos that recur as dependencies, so no deterministic count agrees with it.
#
# Pure read-only: it parses tracked files, runs no tool the configs drive,
# and needs nothing installed. Usage: tests/readme-counts.sh
# =============================================================================
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
LSP_LUA="$ROOT/.config/nvim/lua/plugins/lsp.lua"
DAP_LUA="$ROOT/.config/nvim/lua/plugins/coding.lua"
README="$ROOT/README.md"

for f in "$LSP_LUA" "$DAP_LUA" "$README"; do
  if [[ ! -f "$f" ]]; then
    printf 'FAIL: expected file is missing: %s\n' "$f" >&2
    exit 1
  fi
done

# Count the distinct quoted entries in a `local NAME = { ... }` Lua table.
# Comments inside the block carry no "quoted/slashless" strings, so they do
# not inflate the tally.
count_lua_table() {
  local name="$1" file="$2"
  awk -v n="$name" '
    $0 ~ "^local " n " = \\{" { f = 1; next }
    f && /^\}/                { f = 0 }
    f                         { print }
  ' "$file" | grep -oE '"[A-Za-z0-9_.-]+"' | sort -u | wc -l | tr -d ' '
}

# The DAP adapters live in the single inline `ensure_installed = { ... }`
# inside the mason-nvim-dap block -- scoped to that block so a second inline
# list added elsewhere in coding.lua cannot be folded in by accident.
count_dap_adapters() {
  awk '
    /mason-nvim-dap/                      { seen = 1 }
    seen && /ensure_installed = \{/       { print; exit }
  ' "$DAP_LUA" | grep -oE '"[A-Za-z0-9_-]+"' | sort -u | wc -l | tr -d ' '
}

# Every number the README puts in front of LABEL must equal ACTUAL. A README
# that disagrees with itself (two different numbers) fails just as a stale one
# does: `sort -u` then collapses to a single expected value only when they agree.
check_metric() {
  local label="$1" actual="$2" regex="$3"
  local advertised count
  advertised="$(grep -oE "$regex" "$README" | grep -oE '^[0-9]+' | sort -u)"

  if [[ -z "$advertised" ]]; then
    printf 'FAIL: %s -- README states no count matching /%s/\n' "$label" "$regex" >&2
    return 1
  fi
  count="$(printf '%s\n' "$advertised" | wc -l | tr -d ' ')"
  if [[ "$count" -ne 1 ]]; then
    printf 'FAIL: %s -- README disagrees with itself: %s (config has %s)\n' \
      "$label" "$(printf '%s' "$advertised" | tr '\n' ' ')" "$actual" >&2
    return 1
  fi
  if [[ "$advertised" -ne "$actual" ]]; then
    printf 'FAIL: %s -- README says %s, config has %s\n' "$label" "$advertised" "$actual" >&2
    return 1
  fi
  printf 'OK: %s -- README and config agree on %s\n' "$label" "$actual"
}

rc=0
check_metric "LSPs"                 "$(count_lua_table servers "$LSP_LUA")"     '[0-9]+ LSPs'         || rc=1
check_metric "formatters/linters"   "$(count_lua_table mason_tools "$LSP_LUA")" '[0-9]+ formatters'   || rc=1
check_metric "DAP adapters"         "$(count_dap_adapters)"                     '[0-9]+ DAP adapters' || rc=1

if [[ "$rc" -eq 0 ]]; then
  echo "OK: all README counts match the Neovim config"
fi
exit "$rc"
