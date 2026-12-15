#!/bin/bash
# Release Unplug: a Developer ID signed, notarized, stapled .dmg on ercwilcom/public.
#
#   ./release.sh               build, notarize, publish unplug-v<VERSION>
#   ./release.sh --no-publish  everything but the upload: the rehearsal
#
# Runs on Claudette over plain ssh (lane 2): no Sparkle key yet, so no login keychain needed.
# Notarizes with the team's App Store Connect API key (ASC_KEY_ID, ASC_ISSUER_ID and
# ~/.appstoreconnect/private_keys/AuthKey_<id>.p8), or else APPLE_ID + APPLE_APP_SPECIFIC_PASSWORD.
# Also needs APPLE_TEAM_ID and, to publish, GH_TOKEN; from ~/.unplug-secrets.env or ~/.peeza-secrets.env.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
cd "$here"

# The code is private; a release asset inherits its repository's visibility, so it goes public here.
REPO="ercwilcom/public"
APP="$here/Unplug.app"
DIST="$here/dist"

die() { echo "!! $*" >&2; exit 1; }

publish=1
case "${1:-}" in
	--no-publish) publish=0 ;;
	"") ;;
	*) echo "usage: $0 [--no-publish]" >&2; exit 2 ;;
esac

load_secrets() {
	local f
	for f in "$HOME/.unplug-secrets.env" "$HOME/.peeza-secrets.env"; do
		if [ -f "$f" ]; then
			set -a
			. "$f"
			set +a
			return 0
		fi
	done
}

# Fails in seconds what would otherwise fail after the build and two notarizations.
preflight() {
	: "${APPLE_TEAM_ID:?APPLE_TEAM_ID missing}"
	choose_notary_credentials
	[ -z "$(git status --porcelain)" ] || die "uncommitted changes: a release is built from a commit"
	grep -q "^## \[$version\]" CHANGELOG.md || die "CHANGELOG.md has no '## [$version]' section"
	[ "$publish" = 1 ] || return 0
	: "${GH_TOKEN:?GH_TOKEN missing}"
	if gh release view "$tag" --repo "$REPO" >/dev/null 2>&1; then
		die "$tag already exists on $REPO: raise VERSION"
	fi
}

notary_auth=()

choose_notary_credentials() {
	local key="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID:-none}.p8"
	if [ -n "${ASC_ISSUER_ID:-}" ] && [ -f "$key" ]; then
		notary_auth=(--key "$key" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
	elif [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]; then
		notary_auth=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD")
	else
		die "no notarization credentials: an App Store Connect API key or APPLE_ID + APPLE_APP_SPECIFIC_PASSWORD"
	fi
}

notarize() { # file
	xcrun notarytool submit "$1" "${notary_auth[@]}" --wait --timeout 30m | sed 's/^/    /'
}

notarize_app() {
	echo "==> notarizing the app (a few minutes)"
	ditto -c -k --keepParent "$APP" "$DIST/notarize.zip"
	notarize "$DIST/notarize.zip"
	rm -f "$DIST/notarize.zip"
	xcrun stapler staple "$APP"
	# spctl is the check a stranger's Mac makes; trust it over the exit codes above.
	spctl -a -t exec "$APP" || die "Gatekeeper rejects the stapled app"
}

make_dmg() {
	echo "==> disk image"
	local stage="$DIST/stage"
	rm -rf "$stage" "$dmg"
	mkdir -p "$stage"
	cp -R "$APP" "$stage/"
	ln -s /Applications "$stage/Applications"
	hdiutil create -quiet -volname "Unplug" -srcfolder "$stage" -ov -format UDZO "$dmg"
	rm -rf "$stage"
	codesign --force --sign "$(security find-identity -v -p codesigning \
		| sed -n "s/.*\"\(Developer ID Application: .*($APPLE_TEAM_ID)\)\".*/\1/p" | head -1)" \
		--timestamp "$dmg"
	# A disk image is its own signed object: it is notarized separately from the app inside.
	notarize "$dmg"
	xcrun stapler staple "$dmg"
	spctl -a -t open --context context:primary-signature "$dmg" || die "Gatekeeper rejects the disk image"
}

release_notes() {
	awk -v v="$version" '$0 ~ "^## \\[" v "\\]" {on=1; next} /^## \[/ {on=0} on' CHANGELOG.md
}

publish_release() {
	echo "==> publishing $tag on $REPO"
	release_notes > "$DIST/notes.md"
	gh release create "$tag" "$dmg" --repo "$REPO" --title "Unplug $version" --notes-file "$DIST/notes.md"
	echo "    https://github.com/$REPO/releases/download/$tag/$(basename "$dmg")"
}

version="$(tr -d '[:space:]' < VERSION)"
tag="unplug-v$version"
dmg="$DIST/Unplug-$version.dmg"

load_secrets
preflight
mkdir -p "$DIST"
echo "==> Unplug $version, universal, Developer ID"
./build.sh --dist
notarize_app
make_dmg
echo "==> $(basename "$dmg"): $(du -h "$dmg" | cut -f1)"
if [ "$publish" = 1 ]; then
	publish_release
else
	echo "==> rehearsal done; not published"
fi
