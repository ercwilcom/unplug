# Distribution — Unplug

A free, open-source menu bar app. The portfolio-wide process, accounts and key rules are the
`distribution` skill; this page is only what is specific here. Update it with the script it describes.

## Channels

| what | channel | ships by | runs on | reaches users |
|---|---|---|---|---|
| macOS 14+, universal | `.dmg` on the `unplug-v*` releases of `ercwilcom/public` | `./release.sh` (`--no-publish` rehearses) | Claudette, lane 2 (plain ssh; no Sparkle key yet) | on download |
| updates | — | — | — | **not shipped**: no Sparkle feed yet; a new version is a new download |
| Homebrew | — | — | — | not shipped (no tap) |

The code repo `ercwilcom/unplug` is private for now; the release lives on the public repo so the
download link works for anyone.

## Cutting a release

1. Raise `VERSION`, add a `## [X.Y.Z]` section to `CHANGELOG.md` (its text becomes the release notes), commit, push.
2. On Claudette, in `~/GitHub/unplug` at that commit: `./release.sh --no-publish`, then, after Eric's yes for that version, `./release.sh`.
3. It builds universal, signs with Developer ID (hardened runtime, secure timestamp), notarizes and staples the app,
   wraps it in a `.dmg` with an Applications link, signs, notarizes and staples the image, checks both with `spctl`,
   and uploads `Unplug-X.Y.Z.dmg` to `unplug-vX.Y.Z`.

## Sizes

| version | app | dmg |
|---|---|---|
| 0.1.0 | 1.2 MB (856 KB binary + 350 KB icon) | measured at release |

## Keys and credentials — never values

| key | class | homes | regeneration |
|---|---|---|---|
| Developer ID Application, team `W293A92DZ8` (matched by team id) | A | laptop login keychain; Claudette's build keychain (`build.sh` unlocks it) | Apple Developer › Certificates |
| Notarization: the team's App Store Connect API key `8JXN437UR5` (`ASC_KEY_ID`, `ASC_ISSUER_ID`, the `.p8` in `~/.appstoreconnect/private_keys/`); fallback the `najco` Apple ID + app-specific password | B | Claudette and laptop; env lines in `~/.peeza-secrets.env` | App Store Connect › Users and Access › Keys |
| `GH_TOKEN` (upload to `ercwilcom/public`) | B | `~/.peeza-secrets.env`, laptop and Claudette | github.com › Settings › Developer settings |

## Not yet

- Sparkle updates (would reuse the one shared EdDSA key, and move the release to lane 4).
- A Homebrew cask, once the repo is public.
