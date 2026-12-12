#!/bin/bash
# Builds Unplug.app next to this script: this Mac's architecture, ad-hoc signed.
#
#   ./build.sh         build
#   ./build.sh --run   build, quit any running copy, open the new one
#
# Local Try builds only. Developer ID, notarization and updates come with distribution.
set -euo pipefail
cd "$(dirname "$0")"

APP="Unplug.app"
version="$(tr -d '[:space:]' < VERSION)"

run=0
case "${1:-}" in
	--run) run=1 ;;
	"") ;;
	*) echo "usage: $0 [--run]" >&2; exit 2 ;;
esac

swift build -c release --product Unplug
bin="$(swift build -c release --show-bin-path)/Unplug"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$bin" "$APP/Contents/MacOS/Unplug"
cp -R Resources/en.lproj "$APP/Contents/Resources/"
sed "s/VERSION/$version/g" Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "built $APP $version"

if [ "$run" = 1 ]; then
	pkill -x Unplug || true
	open "$APP"
fi
