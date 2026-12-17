#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "⚡ Compilando AI Limits Hub (Apple Silicon Release)..."
MOD_CACHE="/tmp/ailimitshub-swift-module-cache"
mkdir -p "$MOD_CACHE" "$SCRIPT_DIR/.build/release"
BIN_PATH="$SCRIPT_DIR/.build/release/AILimitsHub"

xcrun swiftc \
    -O \
    -whole-module-optimization \
    -parse-as-library \
    -swift-version 5 \
    -target arm64-apple-macosx14.0 \
    -module-cache-path "$MOD_CACHE" \
    -lsqlite3 \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    "$SCRIPT_DIR"/Sources/AILimitsHub/*.swift \
    -o "$BIN_PATH"
APP_DIR="$SCRIPT_DIR/AI Limits Hub.app"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/AILimitsHub"
chmod +x "$APP_DIR/Contents/MacOS/AILimitsHub"
# App icon (regenerate with: xcrun swift scripts/make-icon.swift <png>, then iconutil)
cp "$SCRIPT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>es</string>
    <key>CFBundleDisplayName</key>
    <string>AI Limits Hub</string>
    <key>CFBundleExecutable</key>
    <string>AILimitsHub</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.ailimitshub</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AI Limits Hub</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

printf "APPL????" > "$APP_DIR/Contents/PkgInfo"

if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "✅ App creada exitosamente en: $APP_DIR"
