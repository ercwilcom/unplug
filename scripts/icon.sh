#!/bin/bash
# Renders the app icon into Resources/AppIcon.icns.
#
#   scripts/icon.sh [blue|graphite|green]    default: blue
set -euo pipefail
cd "$(dirname "$0")/.."

variant="${1:-blue}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
set_dir="$work/AppIcon.iconset"
mkdir -p "$set_dir"

for size in 16 32 128 256 512; do
	swift scripts/icon.swift "$variant" "$set_dir/icon_${size}x${size}.png" "$size"
	swift scripts/icon.swift "$variant" "$set_dir/icon_${size}x${size}@2x.png" "$((size * 2))"
done
iconutil -c icns "$set_dir" -o Resources/AppIcon.icns
echo "Resources/AppIcon.icns ($variant)"
