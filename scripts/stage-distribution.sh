#!/bin/bash
# Stage only from a clean committed source into a new directory. Never publish.
set -euo pipefail
cd "$(dirname "$0")/.."
die() { echo "$*" >&2; exit 2; }
[[ $# == 2 ]] || die 'Usage: bash scripts/stage-distribution.sh EXACT_COMMIT NEW_OUTPUT_DIRECTORY'
src="$(git rev-parse HEAD)"
[[ "$1" == "$src" ]] || die 'Expected exact checkout commit'
[[ -z "$(git status --porcelain)" ]] || die 'Commit source changes before staging'
identity="${MAGIC_CHARGER_SIGNING_IDENTITY:?Set Developer ID Application identity (not a password)}"
profile="${MAGIC_CHARGER_NOTARY_PROFILE:?Set notarytool Keychain profile name}"
[[ "$identity" == 'Developer ID Application: Arshia Ghaffarian (QYB6GN2HTX)' ]] || die 'Unexpected Developer ID'
[[ ! -e "$2" && ! -L "$2" ]] || die 'Destination must not exist'
out="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
[[ -n "${DEVELOPER_DIR:-}" || ! -d /Applications/Xcode.app/Contents/Developer ]] || export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
/usr/bin/security find-identity -v -p codesigning | grep -F "\"$identity\"" >/dev/null || die 'Signing identity unavailable'
/usr/bin/xcrun notarytool history --keychain-profile "$profile" >/dev/null
work="$(mktemp -d "$(dirname "$out")/.magic-charger-release.XXXXXX")"
cleanup() {
    if [[ "$?" == 0 ]]; then rm -rf "$work"
    else echo "Staging failed. Retained private staging workspace and any Apple submission receipts: $work" >&2
    fi
}
trap cleanup EXIT
git clone --quiet --local --no-checkout . "$work/src"
cd "$work/src"
git checkout --quiet --detach "$src"
version="$(cat VERSION)"
build="$(cat BUILD_NUMBER)"
unset APP_BUILD MAGIC_CHARGER_DIST_DIR
[[ -s release/SparklePublicKey.txt ]] || die 'Missing committed Magic Charger public key'
swift package resolve --force-resolved-versions
tools="$PWD/.build/artifacts/sparkle/Sparkle/bin"
key="$("$tools/generate_keys" --account magic-charger -p)"
[[ "$key" == "$(cat release/SparklePublicKey.txt)" ]] || die 'Dedicated Sparkle key does not match the public key pin'
export MAGIC_CHARGER_CONFIGURE_UPDATES=1
EXPECTED_SOURCE_SHA="$src" sh scripts/prepare-release.sh
app="$PWD/build/Magic Charger.app"
plist="$app/Contents/Info.plist"
[[ "$(/usr/bin/plutil -extract SUPublicEDKey raw -o - "$plist")" == "$key" ]] || die 'Invalid embedded update key'
[[ "$(/usr/bin/plutil -extract SUFeedURL raw -o - "$plist")" == 'https://github.com/arshiaghaf/magic-charger/releases/latest/download/appcast.xml' ]] || die 'Invalid embedded update feed'
fw="$app/Contents/Frameworks/Sparkle.framework"
sign() { /usr/bin/codesign --force --options runtime --timestamp --sign "$identity" "$1"; }
for item in Autoupdate Updater.app XPCServices/Downloader.xpc XPCServices/Installer.xpc; do
    sign "$fw/Versions/Current/$item"
done
sign "$fw"
sign "$app"
sh scripts/validate-release-bundle.sh "$app" "$version" "$build" LICENSE
/usr/bin/codesign --verify --strict --deep -R='anchor apple generic and certificate leaf[subject.OU] = "QYB6GN2HTX" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$app"
stage="$work/result"
mkdir "$stage"
notarize() {
    receipt="$work/notary-$(basename "$1").json"
    /usr/bin/xcrun notarytool submit "$1" --keychain-profile "$profile" --wait --output-format json > "$receipt"
    /usr/bin/python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); print("Apple notarization:",r["id"],r["status"]); sys.exit(r["status"]!="Accepted")' "$receipt"
}
ditto -c -k --keepParent --sequesterRsrc "$app" "$work/application.zip"
notarize "$work/application.zip"
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute "$app"
MAGIC_CHARGER_DIST_DIR="$stage" sh scripts/package-dmg.sh
name="Magic-Charger-$version.dmg"
dmg="$stage/$name"
/usr/bin/codesign --force --sign "$identity" --timestamp "$dmg"
notarize "$dmg"
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
codesign --verify --strict "$dmg"
spctl --assess --type open --context context:primary-signature "$dmg"
hdiutil verify -quiet "$dmg"
prefix="https://github.com/arshiaghaf/magic-charger/releases/download/v$version/"
"$tools/generate_appcast" --account magic-charger --disable-signing-warning --maximum-deltas 0 --download-url-prefix "$prefix" "$stage"
"$tools/sign_update" --account magic-charger --verify "$stage/appcast.xml"
signature="$(python3 scripts/validate-appcast.py "$stage/appcast.xml" "$dmg" "$version" "$build")"
"$tools/sign_update" --account magic-charger --verify "$dmg" "$signature"
cp "$dmg" "$stage/MagicCharger.dmg"
cmp "$dmg" "$stage/MagicCharger.dmg"
cp dist/BUILD-METADATA.txt "$stage/"
(cd "$stage" && shasum -a 256 "$name" MagicCharger.dmg appcast.xml BUILD-METADATA.txt > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
/usr/bin/python3 -c 'import os,sys; os.rename(sys.argv[1],sys.argv[2])' "$stage" "$out"
printf 'Verified distribution staged at %s; nothing has been published.\n' "$out"
