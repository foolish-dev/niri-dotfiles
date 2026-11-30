#!/usr/bin/env bash
# =============================================================================
# docs/gen-banner.sh -- regenerate the README hero banner (docs/banner.png).
#
# A branded lockup (torch badge + wordmark + tagline) in the Thanatos torch /
# grogu palette. Not a screenshot. The torch is base64-embedded so the SVG is
# self-contained and rsvg-convert needs no external-file access.
#
# Usage: docs/gen-banner.sh   (run from anywhere; needs rsvg-convert + base64)
# =============================================================================
set -euo pipefail
cd -- "$(dirname -- "$0")/.."

torch=".config/fastfetch/thanatos-torch.png"
b64="$(base64 -w0 "$torch")"

svg="$(mktemp --suffix=.svg)"
trap 'rm -f "$svg"' EXIT

cat >"$svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
     width="1200" height="340" viewBox="0 0 1200 340"
     font-family="JetBrainsMono Nerd Font, JetBrains Mono, monospace">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#0b0809"/>
      <stop offset="1" stop-color="#15100f"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.17" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#7a2230" stop-opacity="0.55"/>
      <stop offset="0.5" stop-color="#5a252f" stop-opacity="0.16"/>
      <stop offset="1" stop-color="#5a252f" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="word" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#f6ecec"/>
      <stop offset="1" stop-color="#d7caca"/>
    </linearGradient>
    <clipPath id="round"><rect width="1200" height="340" rx="20"/></clipPath>
  </defs>

  <g clip-path="url(#round)">
    <rect width="1200" height="340" fill="url(#bg)"/>
    <rect width="1200" height="340" fill="url(#glow)"/>
    <rect x="1" y="1" width="1198" height="338" rx="19" fill="none" stroke="#3a2328" stroke-width="2"/>

    <g fill="#ff8a96">
      <circle cx="372" cy="92"  r="2.6" opacity="0.9"/>
      <circle cx="414" cy="146" r="1.8" opacity="0.7"/>
      <circle cx="352" cy="214" r="2.2" opacity="0.8"/>
      <circle cx="436" cy="112" r="1.5" opacity="0.5"/>
      <circle cx="398" cy="244" r="1.9" opacity="0.55"/>
      <circle cx="462" cy="198" r="1.3" opacity="0.4"/>
    </g>

    <image xlink:href="data:image/png;base64,${b64}" x="56" y="54" width="232" height="232"/>

    <text x="336" y="160" font-size="70" font-weight="bold" letter-spacing="1.5"
          xml:space="preserve" fill="url(#word)">THANATOS<tspan fill="#ff6b7a"> LINUX</tspan></text>
    <rect x="340" y="184" width="588" height="4" rx="2" fill="#8b2d3a"/>

    <text x="341" y="228" font-size="21" letter-spacing="0.3" fill="#d9b7bc">Niri · Noctalia · wallpaper-driven theming · MCP-backed agents</text>
    <text x="341" y="264" font-size="19" letter-spacing="0.3" fill="#8f8486">Arch / CachyOS — install + deploy from one Rust binary</text>
  </g>
</svg>
SVG

rsvg-convert -w 2400 -h 680 "$svg" -o docs/banner.png
echo "wrote docs/banner.png ($(magick identify -format '%wx%h' docs/banner.png))"
