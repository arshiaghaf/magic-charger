# Release artifact validation

Release preparation remains separate from publication. It produces an ARM64,
ad-hoc signed, unnotarized DMG and does not install or launch the app, publish a
release, or update a Homebrew tap.

Run `sh scripts/prepare-release.sh` with an installed compatible Swift toolchain.
The script uses `DEVELOPER_DIR` when supplied, otherwise the installed Xcode at
`/Applications/Xcode.app` when available, without changing the global selection.
It runs `swift test --configuration release` before building a release app,
packaging the DMG, checking packaging regressions and verifying its checksum.
An existing versioned DMG must be moved aside explicitly before rebuilding.
`VERSION` is the only version source; the build number is derived by
`python3 scripts/release-version.py "$(cat VERSION)"`.

The release-preparation workflow checks out the PR head SHA (or the dispatch
SHA), verifies that SHA through `EXPECTED_SOURCE_SHA`, and uses this same test
and artifact path. Upload runs only after all checks succeed, only for manual
dispatch, with read-only repository permissions. `dist/BUILD-METADATA.txt` records
the tested source SHA, release configuration, version/build and Swift toolchain
alongside the DMG and `SHA256SUMS`. Local metadata identifies HEAD; local edits
must be committed before treating it as a reproducible release source.

Both `scripts/package-dmg.sh` and `scripts/render-cask.sh` use
`scripts/validate-release-bundle.sh` to require the checkout's bundle identifier,
marketing version, expected build number, release configuration, ARM64 executable,
unchanged project license and strict code-signature integrity, including nested
code. The cask renderer validates the app mounted read-only from the supplied
DMG, independently of the local build. A valid ad-hoc signature establishes
integrity checks, not Developer ID trust or Apple notarization.

`sh Tests/Packaging/check-release-gate.sh` rejects a mismatched source SHA, then
compiles an intentionally failing release test in a temporary package and verifies
no app build or artifact is created.
After real packaging, `sh Tests/Packaging/check-artifacts.sh` accepts the actual
release DMG and rejects independent fixtures with a wrong identifier, version,
build, debug configuration, missing/changed license or invalid signature. These
checks never launch the packaged app and do not establish hardware behavior,
GUI correctness, minimum-OS compatibility or notification delivery.

## Signed public releases

The public app is for Apple Silicon on macOS 14 or later. The ordinary
preparation job above deliberately has no signing credentials and does **not**
enable the public update feed or produce a public installer. For distribution, use a trusted Mac, a reviewed,
green commit, and a clean checkout. Neither a scheduled job nor a PR has access
to Developer ID, notarization, release publishing or the update signing account.

1. Set the marketing version in `VERSION` in Toronto calendar format
   `YYYY.MDD.N`: the month and two-digit day are stored as one integer
   (January 4 is `104`), and `N` is the daily release sequence (1–99).
   The release date must be valid and at least 2026-01-01. Build numbers
   are derived as 1,000,000 + (whole calendar days since 2026-01-01 × 100)
   + sequence (calculate the ordinal using only the calendar date, independent
   of local clock changes). This preserves ordering across month/year/leap-day boundaries
   and supersedes the legacy 0.1.0 build number 1. Never reuse a public
   version, build number or tag; don't overwrite historical release assets.
   To choose a new version, obtain the Toronto date with `TZ=America/Toronto date '+%Y %m %d'`,
   list published releases and tags with `gh release list --limit 100` and
   `git ls-remote --tags origin`, and choose the calendar day's next unused
   sequence above any already reserved or published sequence. For example,
   the historical 0.1.0 (build 1, tag v0.1.0) uses release display title
   2026.1228.1, so 2026.1228.2 is the first actual CalVer release. The old
   title change does not change its historical tag, app bundle or signed feed.
2. One-time setup: install the team's Developer ID Application certificate and
   private key in Keychain, configure an Apple `notarytool` profile for the same
   team, and use the pinned Sparkle distribution's `generate_keys --account
   magic-charger` to provision this app's distinct update signing key. Commit
   **only** its public output (`generate_keys --account magic-charger -p`) to
   `release/SparklePublicKey.txt`. Preserve the release key in accordance with
   your secure key-backup policy. Never export a secret into the repository
   or CI logs, and do not silently replace a released key. Signed-feed verification
   never falls back to an unverified feed; if this key is lost, users must
   manually reinstall a newly signed release. Scheduled checking is opt-in,
   installation always requires the user, and profiling is disabled.
3. Set `MAGIC_CHARGER_SIGNING_IDENTITY` to the full Developer ID Application
   identity and `MAGIC_CHARGER_NOTARY_PROFILE` to the Keychain profile name.
   Run `bash scripts/stage-distribution.sh "$(git rev-parse HEAD)" ../magic-charger-release`.
   Use a **new** destination directory. The script clones the exact commit;
   downloads the checksum-pinned Sparkle release via SwiftPM; runs release tests
   and packaging checks; signs nested code inside out with hardened runtime and
   secure timestamps; notarizes and staples both the app and its final DMG;
   then verifies Gatekeeper, feed and archive signatures and checksums. Nothing
   is uploaded to GitHub by this command.
4. Create a draft GitHub release tagged `v<VERSION>` at that exact commit.
   Upload the **whole staged file set** and verify downloaded checksums before
   making the release public and latest. Never overwrite earlier release assets.
   The versioned DMG is the immutable enclosure; `MagicCharger.dmg` is an
   identical copy for the permanent download. The feed and its enclosure are
   signed; do not edit the generated XML by hand.
5. On a clean install, verify launch, the settings menu and **Check for
   Updates** from the published app. Check both public endpoints and the tagged
   enclosure before updating the Homebrew cask and install links. Verify that the previous public version updates itself and the newly
   installed version reports "up to date".

Permanent URLs:
- DMG: <https://github.com/arshiaghaf/magic-charger/releases/latest/download/MagicCharger.dmg>
- Feed: <https://github.com/arshiaghaf/magic-charger/releases/latest/download/appcast.xml>

References: [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution),
[Sparkle code signing](https://sparkle-project.org/documentation/sandboxing/#code-signing),
and [publishing an update](https://sparkle-project.org/documentation/publishing/).
