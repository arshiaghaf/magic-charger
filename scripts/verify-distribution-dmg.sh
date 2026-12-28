#!/bin/sh
# Verify the actual installer contents, not the source bundle beside it.
set -eu
cd "$(dirname "$0")/.."
if [ "$#" != 1 ] || [ ! -f "$1" ]; then
    echo 'Usage: sh scripts/verify-distribution-dmg.sh VERSIONED_DMG' >&2
    exit 2
fi
dmg="$1"
requirement='anchor apple generic and certificate leaf[subject.OU] = "QYB6GN2HTX" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
codesign --verify --strict -R="$requirement" "$dmg"
xcrun stapler validate "$dmg"
spctl --assess --type open --context context:primary-signature "$dmg"
hdiutil verify -quiet "$dmg"
mount="$(mktemp -d "${TMPDIR:-/tmp}/magic-charger-verified.XXXXXX")"
attached=0
cleanup() {
    if [ "$attached" = 1 ]; then hdiutil detach -quiet "$mount" || { echo "Retained mount: $mount" >&2; return; }; fi
    rmdir "$mount"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$dmg"
attached=1
app="$mount/Magic Charger.app"
MAGIC_CHARGER_CONFIGURE_UPDATES=1 sh scripts/validate-release-bundle.sh "$app" "$(cat VERSION)" "$(python3 scripts/release-version.py "$(cat VERSION)")" LICENSE
codesign --verify --strict --deep -R="$requirement" "$app"
xcrun stapler validate "$app"
spctl --assess --type execute "$app"
hdiutil detach -quiet "$mount"
attached=0
