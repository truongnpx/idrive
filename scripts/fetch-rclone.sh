#!/usr/bin/env bash
# Downloads the pinned rclone release used as iDrive's sync/mount engine.
#
# Usage:
#   scripts/fetch-rclone.sh                 # host architecture -> Vendor/rclone
#   scripts/fetch-rclone.sh arm64           # -> Vendor/rclone-arm64
#   scripts/fetch-rclone.sh amd64           # -> Vendor/rclone-amd64
#   scripts/fetch-rclone.sh universal       # both, lipo-ed -> Vendor/rclone
#
# Environment:
#   RCLONE_VERSION  override pinned version (default 1.76.1)
#   SKIP_CHECKSUM=1 skip SHA-256 verification (not recommended)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RCLONE_VERSION="${RCLONE_VERSION:-1.76.1}"
VENDOR="$ROOT/Vendor"
mkdir -p "$VENDOR"

# Pinned SHA-256 checksums for rclone v1.76.1 (published on rclone.org/downloads).
# Plain `case` lookup instead of associative arrays so this runs on the
# bash 3.2 that ships with macOS.
pinned_sha256() {
  case "$1" in
    arm64) echo "f8a11796fca19cf93e8f2ea9975c63ce976b48975af3f3ccf734441479eac292" ;;
    amd64) echo "e87e6578a46f1f4fc6c47f06cc998b738c6ef4499ead8409f1a85fef63386213" ;;
    *) echo "" ;;
  esac
}

sha256_of() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

fetch_arch() {
  local arch="$1"
  local os_arch
  case "$arch" in
    arm64) os_arch="arm64" ;;
    amd64) os_arch="amd64" ;;
    *) echo "error: unsupported arch '$arch' (use arm64 or amd64)" >&2; exit 1 ;;
  esac

  local zip="rclone-v${RCLONE_VERSION}-osx-${os_arch}.zip"
  local url="https://downloads.rclone.org/v${RCLONE_VERSION}/${zip}"
  local work="$VENDOR/.work-${arch}"
  mkdir -p "$work"

  echo "==> Downloading $url"
  curl -fL --retry 3 --retry-delay 2 -o "$work/$zip" "$url"

  if [[ "${SKIP_CHECKSUM:-0}" != "1" ]]; then
    local actual expected
    actual="$(sha256_of "$work/$zip")"
    expected="$(pinned_sha256 "$arch")"
    if [[ "$RCLONE_VERSION" == "1.76.1" && -n "$expected" ]]; then
      if [[ "$actual" != "$expected" ]]; then
        echo "error: checksum mismatch for $zip" >&2
        echo "  expected: $expected" >&2
        echo "  actual:   $actual" >&2
        exit 1
      fi
      echo "    checksum OK ($actual)"
    else
      echo "    note: no pinned checksum for rclone $RCLONE_VERSION ($arch); got $actual"
    fi
  fi

  unzip -q -o "$work/$zip" -d "$work"
  local extracted="$work/rclone-v${RCLONE_VERSION}-osx-${os_arch}/rclone"
  [[ -f "$extracted" ]] || { echo "error: rclone binary not found in archive" >&2; exit 1; }
  install -m 755 "$extracted" "$work/rclone"
  rm -rf "$work/rclone-v${RCLONE_VERSION}-osx-${os_arch}" "$work/$zip"

  case "$arch" in
    arm64) DEST="$VENDOR/rclone-arm64" ;;
    amd64) DEST="$VENDOR/rclone-amd64" ;;
  esac
  mv -f "$work/rclone" "$DEST"
  rmdir "$work" 2>/dev/null || true
  echo "    -> $DEST"
}

case "$(uname -m)" in
  arm64) HOST_ARCH="arm64" ;;
  x86_64) HOST_ARCH="amd64" ;;
  *) HOST_ARCH="arm64" ;;
esac

case "${1:-$HOST_ARCH}" in
  arm64|amd64)
    fetch_arch "$1"
    if [[ "$1" == "$HOST_ARCH" ]]; then
      cp -f "$VENDOR/rclone-$1" "$VENDOR/rclone"
    fi
    ;;
  universal)
    fetch_arch arm64
    fetch_arch amd64
    lipo -create -output "$VENDOR/rclone" "$VENDOR/rclone-arm64" "$VENDOR/rclone-amd64"
    echo "==> lipo universal -> $VENDOR/rclone"
    ;;
  *)
    echo "usage: $0 [arm64|amd64|universal]" >&2
    exit 1
    ;;
esac

"$VENDOR/rclone" version | head -1
