#!/usr/bin/env bash
# =============================================================================
# docs/gen-banner.sh -- regenerate the README hero banner (docs/banner.png).
#
# The source is docs/banner.svg: the thanatos sigil set (winged inverted torch
# in a crimson halo, wordmark, tagline) shared with the other foolish-dev
# repos' banners. Not a screenshot. Edit the SVG, then rerun this.
#
# Usage: docs/gen-banner.sh   (run from anywhere; needs rsvg-convert)
# =============================================================================
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
rsvg-convert -w 2400 docs/banner.svg -o docs/banner.png
