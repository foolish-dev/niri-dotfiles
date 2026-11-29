#!/usr/bin/env bash
# =============================================================================
# tests/readme-tree.sh -- the README tests tree matches tests/
#
# The README's `tests/` layout block is headed "all run in CI" and names every
# suite. Nothing kept it honest, so it silently fell behind each time a suite
# was added. This fails when the filenames listed in that block and the actual
# tests/*.{sh,py} files drift apart, in either direction. (It lists itself, so
# a missing entry for this very file is caught too.)
#
# Usage: tests/readme-tree.sh
# =============================================================================
set -euo pipefail

SUITE_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(cd -- "$SUITE_DIR/.." && pwd)"
README="$REPO_ROOT/README.md"

# Filenames inside the README's `tests/` tree block: from the `├── tests/`
# header to the next top-level entry, pull each .sh/.py leaf.
listed="$(
  awk '
    /^├── tests\// { intree = 1; next }
    intree && /^[├└]── / { intree = 0 }
    intree && match($0, /[A-Za-z0-9._-]+\.(sh|py)/) {
      print substr($0, RSTART, RLENGTH)
    }
  ' "$README" | sort -u
)"

# The suites actually on disk.
actual="$(
  find "$REPO_ROOT/tests" -maxdepth 1 -type f \( -name '*.sh' -o -name '*.py' \) \
    -printf '%f\n' | sort -u
)"

if [ "$listed" = "$actual" ]; then
  printf 'readme-tree: OK -- the README tests tree lists exactly tests/*.{sh,py} (%d)\n' \
    "$(printf '%s\n' "$actual" | grep -c .)"
  exit 0
fi

echo "readme-tree: MISMATCH between the README tests tree and tests/" >&2
echo "  (< listed in README only; > present in tests/ only)" >&2
diff <(printf '%s\n' "$listed") <(printf '%s\n' "$actual") >&2 || true
exit 1
