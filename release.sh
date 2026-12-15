#!/bin/bash
# Release Unplug: a signed, notarized .dmg plus the Sparkle update on ercwilcom/public.
#
#   ./release.sh               build, notarize, sign the update, publish unplug-v<VERSION> and the feed
#   ./release.sh --no-publish  everything but the upload: the rehearsal
#
# Runs on Claudette in her GUI session (gui-job.sh): sign_update reads the EdDSA key
# from her login keychain, which plain ssh sees locked.
# Notarizes with the team's App Store Connect API key (ASC_KEY_ID, ASC_ISSUER_ID and
# ~/.appstoreconnect/private_keys/AuthKey_<id>.p8), or else APPLE_ID + APPLE_APP_SPECIFIC_PASSWORD.
# Also needs APPLE_TEAM_ID and, to publish, GH_TOKEN; from ~/.unplug-secrets.env or ~/.peeza-secrets.env.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
cd "$here"

# Releases live beside the other apps' feeds; the feed URL baked into every installed copy pins this repo.
REPO="ercwilcom/public"
APP="$here/Unplug.app"
DIST="$here/dist"
# Never delete this tag: the feed URL baked into every installed copy points at it.
ROLLING="latest-unplug"
SIGN_UPDATE="$here/vendor/Sparkle-2.9.5/bin/sign_update"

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

# The zip is what an installed copy downloads; its EdDSA signature is the whole trust decision.
sign_update_zip() {
	echo "==> update archive"
	ditto -c -k --keepParent "$APP" "$zip"
	# sign_update reports failures on stdout; keep both streams for the message.
	sig_attrs="$("$SIGN_UPDATE" "$zip" 2>&1)" \
		|| die "sign_update failed: $sig_attrs. Running in her GUI session (gui-job.sh)?"
	case "$sig_attrs" in
		*sparkle:edSignature=*) ;;
		*) die "sign_update printed no signature: $sig_attrs" ;;
	esac
}

# One item: Sparkle reads only the newest applicable one.
write_appcast() {
	local enclosure notes_html pubdate
	enclosure="https://github.com/$REPO/releases/download/$tag/$(basename "$zip")"
	notes_html="$(release_notes | awk -f scripts/notes-html.awk)"
	pubdate="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
	cat > "$DIST/appcast.xml" <<-XML
	<?xml version="1.0" encoding="utf-8"?>
	<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
	  <channel>
	    <title>Unplug</title>
	    <link>$feed</link>
	    <description>Updates for Unplug.</description>
	    <language>en</language>
	    <item>
	      <title>$version</title>
	      <pubDate>$pubdate</pubDate>
	      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
	      <description><![CDATA[
	$notes_html
	      ]]></description>
	      <enclosure url="$enclosure" sparkle:version="$version" sparkle:shortVersionString="$version" type="application/octet-stream" $sig_attrs />
	    </item>
	  </channel>
	</rss>
	XML
	xmllint --noout "$DIST/appcast.xml" || die "appcast.xml is not valid XML"
}

# Checks what GitHub stored, not what the upload returned: --clobber deletes then re-uploads.
upload_rolling() { # file
	local file="$1" want got attempt
	want="sha256:$(shasum -a 256 "$file" | cut -d' ' -f1)"
	for attempt in 1 2 3; do
		gh release upload "$ROLLING" "$file" --repo "$REPO" --clobber || true
		got="$(gh release view "$ROLLING" --repo "$REPO" --json assets \
			--jq ".assets[] | select(.name == \"$(basename "$file")\") | .digest")"
		[ "$got" = "$want" ] && return 0
		echo "    $(basename "$file") reads back as '${got:-nothing}' (try $attempt)" >&2
	done
	return 1
}

ensure_rolling_release() {
	gh release view "$ROLLING" --repo "$REPO" >/dev/null 2>&1 && return 0
	gh release create "$ROLLING" --repo "$REPO" --prerelease --title "Unplug: update feed" \
		--notes "The Sparkle feed every installed Unplug reads, and the newest disk image as Unplug.dmg. Do not delete this release or its tag."
}

# The feed is uploaded last, once the archive it points at is downloadable.
publish_release() {
	echo "==> publishing $tag on $REPO"
	release_notes > "$DIST/notes.md"
	gh release create "$tag" "$dmg" "$zip" --repo "$REPO" --title "Unplug $version" --notes-file "$DIST/notes.md"
	ensure_rolling_release
	cp -f "$dmg" "$DIST/Unplug.dmg"
	upload_rolling "$DIST/Unplug.dmg" || die "the rolling Unplug.dmg did not upload; $tag is published"
	upload_rolling "$DIST/appcast.xml" || die "THE APPCAST DID NOT UPLOAD; $tag is published and no installed copy will see it"
	verify_feed
}

# The CDN takes up to a minute to serve the new feed.
verify_feed() {
	local got="" attempt
	for attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do
		got="$(curl -fsSL --max-time 30 "$feed" | sed -n 's/.*sparkle:version="\([^"]*\)".*/\1/p' | head -1 || true)"
		[ "$got" = "$version" ] && break
		echo "    feed serves '${got:-nothing}', waiting ($attempt)"
		sleep 5
	done
	[ "$got" = "$version" ] || die "$feed serves '${got:-nothing}', not $version"
	echo "==> live: $feed offers $version"
	echo "    download: https://github.com/$REPO/releases/download/$ROLLING/Unplug.dmg"
}

version="$(tr -d '[:space:]' < VERSION)"
tag="unplug-v$version"
dmg="$DIST/Unplug-$version.dmg"
zip="$DIST/Unplug-$version.zip"
feed="https://github.com/$REPO/releases/download/$ROLLING/appcast.xml"
sig_attrs=""

load_secrets
preflight
mkdir -p "$DIST"
echo "==> Unplug $version, universal, Developer ID"
./build.sh --dist
notarize_app
make_dmg
sign_update_zip
write_appcast
echo "==> sizes: app $(du -sh "$APP" | cut -f1), dmg $(du -h "$dmg" | cut -f1), update zip $(du -h "$zip" | cut -f1)"
if [ "$publish" = 1 ]; then
	publish_release
else
	echo "==> rehearsal done; not published"
fi
