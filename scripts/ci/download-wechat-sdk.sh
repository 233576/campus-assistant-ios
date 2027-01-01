#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VENDOR_DIR="$ROOT_DIR/Vendor"
XCFRAMEWORK="$VENDOR_DIR/WechatOpenSDK.xcframework"
SDK_URL="https://dldir1.qq.com/WechatWebDev/opensdk/XCFramework/OpenSDK2.1.1.zip"
EXPECTED_SHA256="57d4e48f89400b1eafed1284623beceadbf1182923e2755411982daeee6a79bd"

echo "Downloading official WeChat OpenSDK 2.1.1..."
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

curl --fail --location --retry 3 --connect-timeout 20 \
  "$SDK_URL" -o "$WORK_DIR/OpenSDK2.1.1.zip"

ACTUAL_SHA256="$(shasum -a 256 "$WORK_DIR/OpenSDK2.1.1.zip" | awk '{print $1}')"
if [[ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]]; then
  echo "ERROR: WeChat OpenSDK checksum mismatch: $ACTUAL_SHA256" >&2
  exit 1
fi

mkdir -p "$WORK_DIR/unpacked" "$VENDOR_DIR"
ditto -x -k "$WORK_DIR/OpenSDK2.1.1.zip" "$WORK_DIR/unpacked"
SDK_SOURCE="$WORK_DIR/unpacked/WechatOpenSDK.xcframework"
if [[ ! -d "$SDK_SOURCE/ios-arm64/WechatOpenSDK.framework" ]]; then
  echo "ERROR: official archive did not contain the expected iOS WechatOpenSDK.xcframework." >&2
  exit 1
fi

rm -rf "$XCFRAMEWORK"
ditto "$SDK_SOURCE" "$XCFRAMEWORK"
echo "WeChat OpenSDK 2.1.1 downloaded and verified."
