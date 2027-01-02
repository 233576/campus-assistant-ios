#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROJECT_NAME="CampusAssistant"
SCHEME_NAME="CampusAssistant"
APP_NAME="CampusAssistant"
APP_BUNDLE_ID="com.lnedu.campusassistant"
APP_DISPLAY_NAME="校园助手"
APP_VERSION="1.0.0"
MIN_IOS="16.0"
IPA_NAME="CampusAssistant-unsigned.ipa"
WIDGET_NAME="CampusWidget"
WIDGET_BUNDLE_ID="com.lnedu.campusassistant.CampusWidget"

BUILD_DIR="$ROOT_DIR/build"
APP_PATH="$BUILD_DIR/Build/Products/Release-iphoneos/$APP_NAME.app"
PACKAGE_DIR="$ROOT_DIR/package"
VERIFY_DIR="$ROOT_DIR/.ipa-verify"
LISTING_PATH="$ROOT_DIR/ipa-listing.txt"

log() {
  printf '\n===== %s =====\n' "$*"
}

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

plist_value() {
  local key="$1"
  local plist="$2"
  plutil -extract "$key" raw -o - "$plist"
}

assert_plist_value() {
  local label="$1"
  local key="$2"
  local expected="$3"
  local plist="$4"
  local actual

  actual="$(plist_value "$key" "$plist")"
  printf '%s (%s) = %s\n' "$label" "$key" "$actual"
  [[ "$actual" == "$expected" ]] || fail "$label: $key 期望 '$expected'，实际 '$actual'"
}

assert_app_fields() {
  local app="$1"
  local plist="$app/Info.plist"

  [[ -f "$plist" ]] || fail "缺少 $plist"
  [[ -f "$app/$APP_NAME" ]] || fail "缺少可执行文件 $app/$APP_NAME"

  assert_plist_value "Info.plist" "CFBundleIdentifier" "$APP_BUNDLE_ID" "$plist"
  assert_plist_value "Info.plist" "CFBundleName" "$APP_DISPLAY_NAME" "$plist"
  assert_plist_value "Info.plist" "CFBundleDisplayName" "$APP_DISPLAY_NAME" "$plist"
  assert_plist_value "Info.plist" "CFBundleExecutable" "$APP_NAME" "$plist"
  assert_plist_value "Info.plist" "CFBundleShortVersionString" "$APP_VERSION" "$plist"
  assert_plist_value "Info.plist" "MinimumOSVersion" "$MIN_IOS" "$plist"

  local archs
  archs="$(lipo -archs "$app/$APP_NAME")"
  printf 'Binary architectures: %s\n' "$archs"
  [[ " $archs " == *" arm64 "* ]] || fail "二进制不包含 arm64: $archs"
  [[ "$archs" != *"x86_64"* ]] || fail "二进制包含模拟器架构 x86_64: $archs"
  [[ "$archs" != *"arm64-simulator"* ]] || fail "二进制包含模拟器架构: $archs"

  if find "$app" -type d -name "_CodeSignature" -print -quit | grep -q .; then
    fail "发现 _CodeSignature 目录"
  fi
  if find "$app" -type f -name "embedded.mobileprovision" -print -quit | grep -q .; then
    fail "发现 embedded.mobileprovision"
  fi

  echo "No _CodeSignature directory or embedded mobileprovision found."
}

assert_live_activity_configuration() {
  local app="$1"
  local widget="$app/PlugIns/$WIDGET_NAME.appex"
  local plist="$widget/Info.plist"

  [[ -d "$widget" ]] || fail "缺少 Widget Extension: $widget"
  [[ -f "$plist" ]] || fail "缺少 $plist"
  [[ -f "$widget/$WIDGET_NAME" ]] || fail "缺少扩展可执行文件 $widget/$WIDGET_NAME"

  assert_plist_value "App Info.plist" "NSSupportsLiveActivities" "true" "$app/Info.plist"
  assert_plist_value "CampusWidget Info.plist" "CFBundleIdentifier" "$WIDGET_BUNDLE_ID" "$plist"
  assert_plist_value "CampusWidget Info.plist" "MinimumOSVersion" "$MIN_IOS" "$plist"
  assert_plist_value "CampusWidget Info.plist" "NSExtension.NSExtensionPointIdentifier" "com.apple.widgetkit-extension" "$plist"

  local widget_archs
  widget_archs="$(lipo -archs "$widget/$WIDGET_NAME")"
  printf 'CampusWidget binary architectures: %s\n' "$widget_archs"
  [[ " $widget_archs " == *" arm64 "* ]] || fail "CampusWidget 二进制不包含 arm64: $widget_archs"
  [[ "$widget_archs" != *"x86_64"* ]] || fail "CampusWidget 二进制包含模拟器架构 x86_64: $widget_archs"
  [[ "$widget_archs" != *"arm64-simulator"* ]] || fail "CampusWidget 二进制包含模拟器架构: $widget_archs"
}

log "Environment"
uname -a
sw_vers
xcodebuild -version
command -v xcodebuild
xcodegen --version
command -v xcodegen

log "Prepare WeChat native pay configuration"
bash scripts/ci/configure-wechat.sh

log "Download official WeChat OpenSDK"
bash scripts/ci/download-wechat-sdk.sh

log "Remove stale build and package outputs"
rm -rf "$BUILD_DIR" "$PACKAGE_DIR" "$VERIFY_DIR"
rm -f "$IPA_NAME" "$LISTING_PATH"

log "Generate Xcode project"
xcodegen generate --spec project.yml
[[ -d "$PROJECT_NAME.xcodeproj" ]] || fail "未生成 $PROJECT_NAME.xcodeproj"

log "Clean"
xcodebuild \
  -project "$PROJECT_NAME.xcodeproj" \
  -scheme "$SCHEME_NAME" \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$BUILD_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  CODE_SIGN_ENTITLEMENTS="" \
  clean

log "Build unsigned app (iphoneos, Release)"
xcodebuild \
  -project "$PROJECT_NAME.xcodeproj" \
  -scheme "$SCHEME_NAME" \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$BUILD_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  CODE_SIGN_ENTITLEMENTS="" \
  build

[[ -d "$APP_PATH" ]] || fail "未找到构建产物 $APP_PATH"

log "Verify built .app"
assert_app_fields "$APP_PATH"
assert_live_activity_configuration "$APP_PATH"

log "Create Payload and IPA"
mkdir -p "$PACKAGE_DIR/Payload"
ditto "$APP_PATH" "$PACKAGE_DIR/Payload/$APP_NAME.app"
rm -f "$IPA_NAME"
(
  cd "$PACKAGE_DIR"
  zip -qry -X "$ROOT_DIR/$IPA_NAME" Payload
)
[[ -f "$IPA_NAME" ]] || fail "IPA 未生成"

log "List IPA entries"
unzip -l "$IPA_NAME" | tee "$LISTING_PATH"
grep -q "Payload/$APP_NAME.app/Info.plist" "$LISTING_PATH" || fail "IPA 缺少 Info.plist"
grep -q "Payload/$APP_NAME.app/$APP_NAME" "$LISTING_PATH" || fail "IPA 缺少可执行文件"
grep -Fq "Payload/$APP_NAME.app/PlugIns/$WIDGET_NAME.appex/Info.plist" "$LISTING_PATH" || fail "IPA 缺少 CampusWidget 扩展"
if grep -q "_CodeSignature" "$LISTING_PATH"; then
  fail "IPA 包含 _CodeSignature"
fi
if grep -q "Payload/Payload/" "$LISTING_PATH"; then
  fail "IPA 中存在嵌套 Payload 目录"
fi

log "Unpack and verify IPA"
rm -rf "$VERIFY_DIR"
mkdir -p "$VERIFY_DIR"
unzip -q "$IPA_NAME" -d "$VERIFY_DIR"
EXTRACTED_APP="$VERIFY_DIR/Payload/$APP_NAME.app"
[[ -d "$EXTRACTED_APP" ]] || fail "解包后缺少 $EXTRACTED_APP"
assert_app_fields "$EXTRACTED_APP"
assert_live_activity_configuration "$EXTRACTED_APP"
rm -rf "$VERIFY_DIR"

log "Result"
du -h "$IPA_NAME"
shasum -a 256 "$IPA_NAME"
