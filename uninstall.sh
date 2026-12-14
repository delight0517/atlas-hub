#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/Applications/Atlas Hub.app"
echo "Uninstalling Atlas Hub..."
pkill -f "AtlasHub" || true
rm -rf "$APP_DIR"
echo "Removed $APP_DIR (your ~/.gemini settings and ~/Backups/atlas-hub backups were preserved)."
