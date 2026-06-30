#!/usr/bin/env bash
# Build WisprFlow.app: compile the SwiftPM executable, assemble a proper app
# bundle (so TCC permissions attach to a stable bundle id), and ad-hoc code-sign.
set -euo pipefail
cd "$(dirname "$0")"

APP="WisprFlow.app"
BIN_NAME="WisprFlow"

echo "▶ Building release binary…"
swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)/$BIN_NAME"

echo "▶ Assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$BIN_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Prefer a stable self-signed identity so TCC permission grants survive rebuilds.
# Falls back to ad-hoc if the cert isn't installed.
SIGN_ID="WisprFlow Self-Signed"
if security find-certificate -c "$SIGN_ID" >/dev/null 2>&1; then
    echo "▶ Code-signing with '$SIGN_ID' (stable identity)…"
    codesign --force --deep --sign "$SIGN_ID" --timestamp=none "$APP"
else
    echo "▶ Ad-hoc code-signing (cert '$SIGN_ID' not installed)…"
    codesign --force --deep --sign - "$APP"
fi
codesign --verify --verbose "$APP"

echo "✓ Built $(pwd)/$APP"
echo "  Run:  open ./$APP    (then grant Microphone, Input Monitoring, Accessibility)"
