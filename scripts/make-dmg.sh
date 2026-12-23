#!/usr/bin/env bash
# Packages dist/iDrive.app into a compressed DMG with a drag-to-Applications
# layout. Result: dist/iDrive-<VERSION>.dmg
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-1.0.2}"
APP="${APP_PATH:-$ROOT/dist/iDrive.app}"
OUT="${DMG_PATH:-$ROOT/dist/iDrive-${VERSION}.dmg}"

[[ -d "$APP" ]] || { echo "error: $APP not found (run scripts/build-app.sh first)" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

echo "==> Staging DMG contents"
ditto "$APP" "$STAGE/iDrive.app"
ln -s /Applications "$STAGE/Applications"

# A tiny README shown in the DMG window.
cat > "$STAGE/Read me.txt" <<EOF
iDrive ${VERSION}
===============

1. Drag iDrive.app into Applications.
2. Open iDrive. On first launch macOS Gatekeeper may warn because the app is
   ad-hoc signed: right-click iDrive.app > Open, or run
     xattr -dr com.apple.quarantine /Applications/iDrive.app
3. Click "Add Drive", pick a provider and sign in with your browser.

iDrive mounts your cloud as a normal volume using a bundled engine (rclone)
and a private loopback WebDAV server. No kernel extension, no admin password.

Source: https://github.com/truongnpx/idrive
License: MIT
EOF

echo "==> Creating $OUT"
rm -f "$OUT"
hdiutil create \
  -volname "iDrive ${VERSION}" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  -fs HFS+ \
  -imagekey zlib-level=9 \
  "$OUT" >/dev/null

echo "==> $(du -h "$OUT" | awk '{print $1}')  $OUT"
if command -v shasum >/dev/null 2>&1; then
  # Store only the file name so the checksum can be verified from any folder.
  (cd "$(dirname "$OUT")" && shasum -a 256 "$(basename "$OUT")" > "$(basename "$OUT").sha256")
  echo "    $(cat "$OUT.sha256")"
fi
