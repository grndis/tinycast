#!/bin/zsh
# Local Debug build from the build branch, signed with the stable self-signed identity.
# The identity is what keeps macOS TCC grants (Accessibility, Automation, …) across rebuilds;
# ad-hoc signing changes the cdhash every build and makes macOS ask again.
set -euo pipefail
cd "$(dirname "$0")/.."

[ "$(git branch --show-current)" = "build" ] || {
    echo "Checkout the build branch first; main is upstream-only." >&2
    exit 1
}

KEYCHAIN="${TINYCAST_KEYCHAIN:-$HOME/Library/Keychains/tinycast.keychain-db}"
IDENTITY="Tinycast Self-Signed"
PASSWORD="${TINYCAST_KEYCHAIN_PASSWORD:-tinycast}"

security unlock-keychain -p "$PASSWORD" "$KEYCHAIN"

xcodebuild build -project Tinycast.xcodeproj -scheme Tinycast -configuration Debug \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData \
    CODE_SIGNING_ALLOWED=NO -quiet

APP="build/DerivedData/Build/Products/Debug/Tinycast Dev.app"
# Build can outlive the keychain's lock timeout; unlock again immediately before signing.
security unlock-keychain -p "$PASSWORD" "$KEYCHAIN"
# Debug stays without hardened runtime: its .debug.dylib has no team for library validation.
codesign --force --deep --timestamp=none --entitlements Tinycast/Tinycast.entitlements \
    --keychain "$KEYCHAIN" --sign "$IDENTITY" "$APP"

ditto -c -k --keepParent "$APP" "Tinycast-Dev-$(git rev-parse --short HEAD).zip"
echo "Signed with $IDENTITY: Tinycast-Dev-$(git rev-parse --short HEAD).zip"
