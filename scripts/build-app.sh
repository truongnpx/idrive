#!/usr/bin/env bash
# Builds iDrive.app into dist/.
#
#   scripts/build-app.sh              # release build for the host arch
#   scripts/build-app.sh --universal  # arm64 + x86_64 universal app
#   scripts/build-app.sh --debug      # debug build (faster, for development)
#
# Environment:
#   VERSION       CFBundleShortVersionString (default 1.0.1)
#   BUILD_NUMBER  CFBundleVersion            (default 1)
#   RCLONE_BIN    explicit rclone binary to embed (optional)
#   APP_PATH      output path (default dist/iDrive.app)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CONFIG="release"
UNIVERSAL=0
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG="debug" ;;
    --universal) UNIVERSAL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

VERSION="${VERSION:-1.0.1}"
BUILD_NUMBER="${BUILD_NUMBER:-2}"
APP_PATH="${APP_PATH:-$ROOT/dist/iDrive.app}"
APP_NAME="iDrive"
MIN_MACOS="13.0"

echo "==> Building $APP_NAME $VERSION ($BUILD_NUMBER), configuration=$CONFIG universal=$UNIVERSAL"

# 1. Swift build -------------------------------------------------------------
# SwiftPM's multi-arch `--arch a --arch b` build goes through XCBuild/PIF,
# where `.swiftLanguageMode(.v5)` is rejected on Xcode 16.x
# ("given: [5], supported: []") even though the CLI Tools build works.
# Building one slice at a time uses the regular build system and works with
# both toolchains, so for universal builds we build each slice and lipo them.
if [[ "$UNIVERSAL" == "1" ]]; then
  SLICES=()
  for arch in arm64 x86_64; do
    echo "==> Building iDrive for $arch"
    SCRATCH=".build/universal-$arch"
    swift build -c "$CONFIG" --arch "$arch" --scratch-path "$SCRATCH"
    BIN_DIR="$(swift build -c "$CONFIG" --arch "$arch" --scratch-path "$SCRATCH" --show-bin-path)"
    SLICE="$BIN_DIR/iDrive"
    [[ -f "$SLICE" ]] || { echo "error: $arch executable not found at $SLICE" >&2; exit 1; }
    SLICES+=("$SLICE")
  done
  mkdir -p ".build/universal-bin"
  EXECUTABLE=".build/universal-bin/iDrive"
  lipo -create "${SLICES[@]}" -output "$EXECUTABLE"
else
  swift build -c "$CONFIG"
  BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
  EXECUTABLE="$BIN_DIR/iDrive"
  [[ -f "$EXECUTABLE" ]] || { echo "error: executable not found at $EXECUTABLE" >&2; exit 1; }
fi

# 2. Icon --------------------------------------------------------------------
ICON_PNG="$ROOT/Resources/icon-1024.png"
ICNS="$ROOT/Resources/AppIcon.icns"
if [[ ! -f "$ICON_PNG" ]]; then
  echo "==> Generating icon"
  mkdir -p "$ROOT/Resources"
  swift "$ROOT/scripts/make-icon.swift" "$ICON_PNG" 1024
fi
if [[ ! -f "$ICNS" || "$ICON_PNG" -nt "$ICNS" ]]; then
  echo "==> Building AppIcon.icns"
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for spec in "16 16x16" "32 16x16@2x" "32 32x32" "64 32x32@2x" \
              "128 128x128" "256 128x128@2x" "256 256x256" "512 256x256@2x" \
              "512 512x512" "1024 512x512@2x"; do
    set -- $spec
    sips -z "$1" "$1" "$ICON_PNG" --out "$ICONSET/icon_$2.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$ICNS"
  rm -rf "$(dirname "$ICONSET")"
fi

# 3. rclone ------------------------------------------------------------------
RCLONE_ARGS=()
if [[ "$UNIVERSAL" == "1" ]]; then
  RCLONE_ARGS+=(universal)
fi
if [[ -z "${RCLONE_BIN:-}" && ! -f "$ROOT/Vendor/rclone" ]] || [[ "$UNIVERSAL" == "1" && ( ! -f "$ROOT/Vendor/rclone-arm64" || ! -f "$ROOT/Vendor/rclone-amd64" ) ]]; then
  SKIP_CHECKSUM="${SKIP_CHECKSUM:-0}" bash "$ROOT/scripts/fetch-rclone.sh" "${RCLONE_ARGS[@]}"
fi
if [[ -n "${RCLONE_BIN:-}" ]]; then
  EMBED_RCLONE="$RCLONE_BIN"
else
  EMBED_RCLONE="$ROOT/Vendor/rclone"
fi
[[ -f "$EMBED_RCLONE" ]] || { echo "error: rclone binary missing ($EMBED_RCLONE)" >&2; exit 1; }

# 4. Bundle ------------------------------------------------------------------
echo "==> Assembling $APP_PATH"
rm -rf "$APP_PATH"
CONTENTS="$APP_PATH/Contents"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources/bin" "$CONTENTS/Resources/en.lproj" "$CONTENTS/Resources/vi.lproj"

cp "$EXECUTABLE" "$CONTENTS/MacOS/iDrive"
install -m 755 "$EMBED_RCLONE" "$CONTENTS/Resources/bin/rclone"
cp "$ICNS" "$CONTENTS/Resources/AppIcon.icns"

cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$CONTENTS/Info.plist"

# Minimal localization folders so Finder/System Settings show localized names.
cat > "$CONTENTS/Resources/en.lproj/InfoPlist.strings" <<'EOF'
"CFBundleDisplayName" = "iDrive";
"CFBundleName" = "iDrive";
EOF
cat > "$CONTENTS/Resources/vi.lproj/InfoPlist.strings" <<'EOF'
"CFBundleDisplayName" = "iDrive";
"CFBundleName" = "iDrive";
EOF

printf 'APPL????' > "$CONTENTS/PkgInfo"

# 5. Strip debug symbols from embedded engine (keeps download size down) ------
if [[ "$CONFIG" == "release" ]]; then
  if [[ "$UNIVERSAL" == "1" ]]; then
    strip -x "$CONTENTS/MacOS/iDrive" 2>/dev/null || true
  else
    strip -x "$CONTENTS/MacOS/iDrive" 2>/dev/null || true
  fi
fi

# 6. Ad-hoc code signature -----------------------------------------------------
echo "==> Signing (ad-hoc)"
codesign --force --sign - --timestamp=none "$CONTENTS/Resources/bin/rclone" >/dev/null
codesign --force --sign - --timestamp=none --identifier "com.truongnpx.idrive" "$APP_PATH" >/dev/null
codesign --verify --deep --strict "$APP_PATH"
echo "    signature OK"

echo "==> Done: $APP_PATH ($(du -sh "$APP_PATH" | awk '{print $1}'))"
lipo -info "$CONTENTS/MacOS/iDrive"
lipo -info "$CONTENTS/Resources/bin/rclone" || true
