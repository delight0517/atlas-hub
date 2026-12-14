#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${ATLAS_HUB_REPO:-https://github.com/delight0517-art/atlas-hub.git}"
APP_DIR="/Applications/Atlas Hub.app"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Installing / Updating Atlas Hub..."
if [ -f "Sources/main.swift" ]; then
  SRC_FILE="Sources/main.swift"
else
  git clone --depth 1 "$REPO_URL" "$TMP_DIR/atlas-hub"
  SRC_FILE="$TMP_DIR/atlas-hub/Sources/main.swift"
fi

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>AtlasHub</string>
    <key>CFBundleIdentifier</key>
    <string>com.rogan.atlas-hub</string>
    <key>CFBundleName</key>
    <string>Atlas Hub</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

swiftc -O -parse-as-library -framework SwiftUI -framework AppKit "$SRC_FILE" -o "$APP_DIR/Contents/MacOS/AtlasHub"
echo "Installed to $APP_DIR"
open "$APP_DIR"
