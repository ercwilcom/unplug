# Distribution — Unplug

A free, open-source menu bar app. The portfolio-wide process, accounts and key rules are the
`distribution` skill; this page is only what is specific here. Update it with the script it describes.

## Channels

| what | channel | ships by | runs on | reaches users |
|---|---|---|---|---|
| macOS 14+, universal | `.dmg` on `unplug-v*` releases of `ercwilcom/public`, and as `Unplug.dmg` on the rolling `latest-unplug` (the README links this one) | `./release.sh` (`--no-publish` rehearses) | Claudette, lane 4 (`gui-job.sh`): `sign_update` needs her login keychain | on download |
| updates | Sparkle 2.9.5: `appcast.xml` on `latest-unplug`, `Unplug-X.Y.Z.zip` on the versioned release. **Never delete `latest-unplug`.** | same script | same | daily check, asks before installing |
| Homebrew | — | — | — | not shipped (no tap) |

The code repo `ercwilcom/unplug` is private for now; the release lives on the public repo so the
download link works for anyone.

## Cutting a release

1. Raise `VERSION`, add a `## [X.Y.Z]` section to `CHANGELOG.md` (its text becomes the release notes), commit, push.
2. On Claudette, in `~/GitHub/unplug` at that commit: `./release.sh --no-publish`, then, after Eric's yes for that version, `./release.sh`.
3. It builds universal, signs with Developer ID (hardened runtime, secure timestamp; Sparkle's parts inside out),
   notarizes and staples the app, wraps it in a `.dmg` (notarized and stapled too), checks both with `spctl`,
   zips the app for Sparkle and signs that with the EdDSA key, writes a one-item `appcast.xml` from the changelog,
   publishes `unplug-vX.Y.Z` (dmg + zip), then uploads `Unplug.dmg` and, last, `appcast.xml` to `latest-unplug`,
   checks GitHub's stored digests, and reads the live feed back until it offers the new version.
4. `VERSION` must rise every release: Sparkle compares it with the installed copy's.

## Sizes

| version | app | dmg |
|---|---|---|
| 0.1.0 without Sparkle (rehearsal) | 1.2 MB | 944 KB |
| 0.1.0 | 4.3 MB (Sparkle 3 MB, binary 856 KB, icon 350 KB) | 1.99 MB; update zip 1.68 MB |

## Keys and credentials — never values

| key | class | homes | regeneration |
|---|---|---|---|
| Developer ID Application, team `W293A92DZ8` (matched by team id) | A | laptop login keychain; Claudette's build keychain (`build.sh` unlocks it) | Apple Developer › Certificates |
| Notarization: the team's App Store Connect API key `8JXN437UR5` (`ASC_KEY_ID`, `ASC_ISSUER_ID`, the `.p8` in `~/.appstoreconnect/private_keys/`); fallback the `najco` Apple ID + app-specific password | B | Claudette and laptop; env lines in `~/.peeza-secrets.env` | App Store Connect › Users and Access › Keys |
| Sparkle EdDSA key, shared by every Mac app (public half in `build.sh`) | A | Claudette's login keychain; vault | see `~/.peeza-secrets-protocol.md` |
| `GH_TOKEN` (upload to `ercwilcom/public`) | B | `~/.peeza-secrets.env`, laptop and Claudette | github.com › Settings › Developer settings |

## Not yet

- A Homebrew cask, once the repo is public.
