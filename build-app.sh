#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
CONFIGURATION="${CONFIGURATION:-debug}"
case "$CONFIGURATION" in debug|release) ;; *) echo "CONFIGURATION must be debug or release" >&2; exit 2 ;; esac
APP_VERSION="$(cat VERSION)"
APP_BUILD="${APP_BUILD:-$(cat BUILD_NUMBER)}"
if ! printf '%s\n' "$APP_VERSION" | LC_ALL=C grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    echo "VERSION must contain a numeric major.minor.patch version" >&2
    exit 2
fi
if ! printf '%s\n' "$APP_BUILD" | LC_ALL=C grep -Eq '^[1-9][0-9]*$'; then
    echo "APP_BUILD must be a positive integer" >&2
    exit 2
fi
swift build --force-resolved-versions --configuration "$CONFIGURATION"
BIN_DIR="$(swift build --configuration "$CONFIGURATION" --show-bin-path)"
APP="build/Magic Charger.app"
# Assemble a fresh bundle: stale nested code must never survive a rebuild.
mkdir -p build
WORK="$(mktemp -d build/.bundle.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
DEST="$APP"
APP="$WORK/Magic Charger.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
SPARKLE=".build/artifacts/sparkle/Sparkle"
ditto "$SPARKLE/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE"

cp "$BIN_DIR/MagicCharger" "$APP/Contents/MacOS/MagicCharger"
cp LICENSE "$APP/Contents/Resources/LICENSE"
cp assets/MagicCharger.icns "$APP/Contents/Resources/MagicCharger.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>co.arshia.magiccharger</string><key>CFBundleName</key><string>Magic Charger</string><key>CFBundleExecutable</key><string>MagicCharger</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleIconFile</key><string>MagicCharger</string><key>CFBundleVersion</key><string>$APP_BUILD</string><key>CFBundleShortVersionString</key><string>$APP_VERSION</string><key>MagicChargerBuildConfiguration</key><string>$CONFIGURATION</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>NSHumanReadableCopyright</key><string>Copyright © 2026 Arshia Ghaf. MIT License.</string><key>LSUIElement</key><true/></dict></plist>
PLIST
# Source-only builds can launch without configuring an update feed.
if [ "${MAGIC_CHARGER_CONFIGURE_UPDATES:-0}" = 1 ]; then
    [ "$CONFIGURATION" = release ] || { echo 'Only a release bundle may use the public feed' >&2; exit 2; }

    KEY="$(cat release/SparklePublicKey.txt)"
    if ! printf '%s' "$KEY" | LC_ALL=C grep -Eq '^[A-Za-z0-9+/]{43}=$'; then
        echo 'Invalid release Sparkle public key' >&2; exit 2
    fi
    /usr/bin/plutil -insert SUPublicEDKey -string "$KEY" "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUFeedURL -string 'https://github.com/arshiaghaf/magic-charger/releases/latest/download/appcast.xml' "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SURequireSignedFeed -bool YES "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUEnableAutomaticChecks -bool NO "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUAutomaticallyUpdate -bool NO "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUAllowsAutomaticUpdates -bool NO "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUSignedFeedFailureExpirationInterval -integer 0 "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SURequireFeedBundleIdentifier -bool YES "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUVerifyUpdateBeforeExtraction -bool YES "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUAllowsPackageUpdates -bool NO "$APP/Contents/Info.plist"
    /usr/bin/plutil -insert SUEnableSystemProfiling -bool NO "$APP/Contents/Info.plist"
fi
codesign --force --sign - "$APP"
if [ -L "$DEST" ]; then echo "Refusing to replace a linked build destination" >&2; exit 2; fi
if [ -e "$DEST" ]; then
    [ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$DEST/Contents/Info.plist")" = co.arshia.magiccharger ] ||
        { echo "Refusing to replace a non-Magic Charger build destination" >&2; exit 2; }
    mv "$DEST" "$WORK/previous.app"
fi
mv "$APP" "$DEST"
