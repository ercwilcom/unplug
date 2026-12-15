#!/bin/bash
# Builds Unplug.app next to this script: universal (Apple Silicon + Intel).
#
#   ./build.sh          build; Developer ID if the keychain has it, ad-hoc otherwise
#   ./build.sh --run    the same, then quit any running copy and open the new one
#   ./build.sh --dist   what release.sh calls: Developer ID required, hardened, timestamped
set -euo pipefail
cd "$(dirname "$0")"

APP="Unplug.app"
TEAM_ID="W293A92DZ8"
version="$(tr -d '[:space:]' < VERSION)"

die() { echo "!! $*" >&2; exit 1; }

run=0
dist=0
case "${1:-}" in
	--run) run=1 ;;
	--dist) dist=1 ;;
	"") ;;
	*) echo "usage: $0 [--run|--dist]" >&2; exit 2 ;;
esac

# On Claudette the certificate sits in a build keychain that relocks every boot; a locked
# keychain still lists the identity and codesign then fails with errSecInternalComponent.
unlock_build_keychain() {
	local kc="$HOME/Library/Keychains/peeza-build.keychain-db" pw="${BUILD_KEYCHAIN_PW:-}" f
	[ -f "$kc" ] || return 0
	for f in "$HOME/.unplug-secrets.env" "$HOME/.peeza-secrets.env"; do
		if [ -z "$pw" ] && [ -f "$f" ]; then
			pw="$(sed -n "s/^PEEZA_BUILD_KEYCHAIN_PW=//p" "$f" | tail -1 | tr -d "'\"")"
		fi
	done
	if [ -n "$pw" ]; then
		security unlock-keychain -p "$pw" "$kc" 2>/dev/null || echo "    (warning: could not unlock $kc)" >&2
	fi
}

# Matched by team id, never by the certificate's display name.
find_identity() {
	security find-identity -v -p codesigning 2>/dev/null \
		| sed -n "s/.*\"\(Developer ID Application: .*($TEAM_ID)\)\".*/\1/p" | head -1
}

unlock_build_keychain
identity="$(find_identity)"
if [ -z "$identity" ]; then
	[ "$dist" = 1 ] && die "no Developer ID Application certificate for team $TEAM_ID in the keychain"
	identity="-"
fi
# Notarization needs a secure timestamp; a dev build skips the round trip to Apple.
stamp="--timestamp=none"
[ "$dist" = 1 ] && stamp="--timestamp"

flags=(-c release --arch arm64 --arch x86_64)
swift build "${flags[@]}" --product Unplug
bin="$(swift build "${flags[@]}" --show-bin-path)/Unplug"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$bin" "$APP/Contents/MacOS/Unplug"
cp -R Resources/en.lproj Resources/AppIcon.icns "$APP/Contents/Resources/"
sed "s/VERSION/$version/g" Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign "$identity" --options runtime "$stamp" "$APP"
codesign --verify --strict "$APP"
echo "built $APP $version (signed: ${identity})"

if [ "$run" = 1 ]; then
	if pkill -x Unplug; then
		while pgrep -x Unplug >/dev/null; do sleep 0.2; done
	fi
	open "$APP"
fi
