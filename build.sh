#!/bin/bash
# Builds Unplug.app next to this script: universal (Apple Silicon + Intel), with Sparkle updates.
#
#   ./build.sh          build; Developer ID if the keychain has it, ad-hoc otherwise
#   ./build.sh --run    the same, then quit any running copy and open the new one
#   ./build.sh --dist   what release.sh calls: Developer ID and Sparkle required, timestamped
set -euo pipefail
cd "$(dirname "$0")"

APP="Unplug.app"
TEAM_ID="W293A92DZ8"
version="$(tr -d '[:space:]' < VERSION)"

# Pinned and fetched into the gitignored vendor/: the framework the app embeds and the
# sign_update tool release.sh signs the feed with.
SPARKLE_VERSION="2.9.5"
SPARKLE_SHA256="015336b601493e05c237964954bff6191370003d94edefe663724c88840d73cc"
sparkle="$PWD/vendor/Sparkle-$SPARKLE_VERSION"
# The feed lives on a rolling tag that must never be deleted: every installed copy reads this URL.
FEED_URL="https://github.com/ercwilcom/public/releases/download/latest-unplug/appcast.xml"
# Public half of the one EdDSA key every Mac app's updates are signed with (private half: Claudette's login keychain).
ED_PUBLIC_KEY="nE+NFXjLaeJ0YOYhI4zi1nV4lchL6CO6J0VYub9iBAk="

die() { echo "!! $*" >&2; exit 1; }

run=0
dist=0
case "${1:-}" in
	--run) run=1 ;;
	--dist) dist=1 ;;
	"") ;;
	*) echo "usage: $0 [--run|--dist]" >&2; exit 2 ;;
esac

fetch_sparkle() {
	[ -d "$sparkle/Sparkle.framework" ] && return 0
	echo "==> fetching Sparkle $SPARKLE_VERSION"
	local tmp got
	tmp="$(mktemp -d)"
	if ! curl -fsSL -o "$tmp/sparkle.tar.xz" \
		"https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"; then
		rm -rf "$tmp"
		return 1
	fi
	got="$(shasum -a 256 "$tmp/sparkle.tar.xz" | cut -d' ' -f1)"
	[ "$got" = "$SPARKLE_SHA256" ] || die "Sparkle checksum mismatch: got $got"
	tar -xJf "$tmp/sparkle.tar.xz" -C "$tmp"
	mkdir -p "$sparkle/bin"
	cp -R "$tmp/Sparkle.framework" "$tmp/LICENSE" "$sparkle/"
	cp "$tmp/bin/sign_update" "$sparkle/bin/"
	rm -rf "$tmp"
}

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

sign() { # path [extra codesign args...]
	local path="$1"
	shift
	codesign --force --sign "$identity" --options runtime "$stamp" "$@" "$path"
}

# A bundle seals what is inside it, so nested code is signed before its container.
# --preserve-metadata=entitlements is Sparkle's own recipe, load-bearing for Autoupdate.
sign_sparkle() {
	local fw="$APP/Contents/Frameworks/Sparkle.framework/Versions/B" part
	for part in "$fw"/XPCServices/*.xpc "$fw/Updater.app" "$fw/Autoupdate"; do
		if [ -e "$part" ]; then
			sign "$part" --preserve-metadata=entitlements
		fi
	done
	sign "$fw"
}

compile() {
	local flags=(-c release --arch arm64 --arch x86_64)
	if [ "$have_sparkle" = 1 ]; then
		flags+=(-Xswiftc -F -Xswiftc "$sparkle" -Xlinker -rpath -Xlinker "@executable_path/../Frameworks")
	fi
	swift build "${flags[@]}" --product Unplug
	bin="$(swift build "${flags[@]}" --show-bin-path)/Unplug"
}

assemble() {
	rm -rf "$APP"
	mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
	cp "$bin" "$APP/Contents/MacOS/Unplug"
	cp -R Resources/en.lproj Resources/AppIcon.icns "$APP/Contents/Resources/"
	sed -e "s|VERSION|$version|g" -e "s|FEED_URL|$FEED_URL|" -e "s|ED_PUBLIC_KEY|$ED_PUBLIC_KEY|" \
		Resources/Info.plist > "$APP/Contents/Info.plist"
	[ "$have_sparkle" = 1 ] || return 0
	mkdir -p "$APP/Contents/Frameworks"
	cp -R "$sparkle/Sparkle.framework" "$APP/Contents/Frameworks/"
	# MIT: the notice travels with the binary.
	cp "$sparkle/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"
}

have_sparkle=0
if fetch_sparkle; then
	have_sparkle=1
else
	[ "$dist" = 1 ] && die "a --dist build needs Sparkle"
	echo "    (no Sparkle: this build will never update itself)" >&2
fi

unlock_build_keychain
identity="$(find_identity)"
if [ -z "$identity" ]; then
	[ "$dist" = 1 ] && die "no Developer ID Application certificate for team $TEAM_ID in the keychain"
	identity="-"
fi
# Notarization needs a secure timestamp; a dev build skips the round trip to Apple.
stamp="--timestamp=none"
[ "$dist" = 1 ] && stamp="--timestamp"

compile
assemble
if [ "$have_sparkle" = 1 ]; then
	sign_sparkle
fi
sign "$APP"
codesign --verify --deep --strict "$APP"
echo "built $APP $version (signed: $identity; Sparkle: $have_sparkle)"

if [ "$run" = 1 ]; then
	if pkill -x Unplug; then
		while pgrep -x Unplug >/dev/null; do sleep 0.2; done
	fi
	open "$APP"
fi
