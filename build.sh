#!/bin/bash
# Builds Unplug.app next to this script: universal (Apple Silicon + Intel), ad-hoc signed.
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

flags=(-c release --arch arm64 --arch x86_64)
swift build "${flags[@]}" --product Unplug
bin="$(swift build "${flags[@]}" --show-bin-path)/Unplug"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$bin" "$APP/Contents/MacOS/Unplug"
cp -R Resources/en.lproj Resources/AppIcon.icns "$APP/Contents/Resources/"
sed "s/VERSION/$version/g" Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "built $APP $version"

if [ "$run" = 1 ]; then
	if pkill -x Unplug; then
		while pgrep -x Unplug >/dev/null; do sleep 0.2; done
	fi
	open "$APP"
fi
