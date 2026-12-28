#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

if [ "$#" -ne 3 ]; then
    echo "Usage: sh scripts/render-cask.sh VERSION PUBLISHED_DMG_FILE RELEASE_ASSET_URL" >&2
    exit 2
fi
VERSION="$1"
ASSET="$2"
URL="$3"
DMG="Magic-Charger-$VERSION.dmg"

if [ "$VERSION" != "$(cat VERSION)" ] ||
   ! python3 scripts/release-version.py "$VERSION" >/dev/null ||
   [ ! -f "$ASSET" ] || [ "$(basename "$ASSET")" != "$DMG" ] ||
   [ "$URL" != "https://github.com/arshiaghaf/magic-charger/releases/download/v$VERSION/$DMG" ]; then
    echo "Expected the checkout version, the published DMG file, and its real HTTPS asset URL" >&2
    exit 2
fi
# Check the supplied release asset itself before declaring an ARM-only cask.
MOUNT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/magic-charger-cask.XXXXXX")"
MOUNTED=0
cleanup() {
    if [ "$MOUNTED" -eq 1 ]; then
        hdiutil detach -quiet "$MOUNT_DIR" || {
            echo "Could not detach release image at $MOUNT_DIR; retaining it for recovery" >&2
            return
        }
    fi
    rmdir "$MOUNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$MOUNT_DIR" "$ASSET"
MOUNTED=1
sh scripts/validate-release-bundle.sh "$MOUNT_DIR/Magic Charger.app" "$VERSION" \
    "$(python3 scripts/release-version.py "$(cat VERSION)")" LICENSE
hdiutil detach -quiet "$MOUNT_DIR"
MOUNTED=0
rmdir "$MOUNT_DIR"
trap - EXIT HUP INT TERM
SHA256="$(shasum -a 256 "$ASSET" | awk '{print $1}')"

cat <<CASK
cask "magic-charger" do
  version "$VERSION"
  sha256 "$SHA256"

  url "https://github.com/arshiaghaf/magic-charger/releases/download/v#{version}/Magic-Charger-#{version}.dmg"
  name "Magic Charger"
  desc "Charging notifications for Magic Keyboard and Magic Mouse"
  homepage "https://github.com/arshiaghaf/magic-charger"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Magic Charger.app"

  uninstall quit: "co.arshia.magiccharger"

  zap trash: [
    "~/Library/Caches/co.arshia.magiccharger",
    "~/Library/Preferences/co.arshia.magiccharger.plist",
    "~/Library/Saved Application State/co.arshia.magiccharger.savedState",
  ]
end
CASK
