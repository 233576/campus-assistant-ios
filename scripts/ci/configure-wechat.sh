#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_FILE="$ROOT_DIR/BuildSupport/WeChat.xcconfig"
APP_ID="${WECHAT_APP_ID:-}"
LINK_HOST="${WECHAT_UNIVERSAL_LINK_HOST:-}"

if [[ -z "$APP_ID" && -z "$LINK_HOST" ]]; then
  echo "WeChat repository variables are not set; using committed BuildSupport/WeChat.xcconfig."
  exit 0
fi

if [[ -z "$APP_ID" || -z "$LINK_HOST" ]]; then
  echo "ERROR: set both WECHAT_APP_ID and WECHAT_UNIVERSAL_LINK_HOST." >&2
  exit 1
fi

if [[ ! "$APP_ID" =~ ^wx[A-Za-z0-9]{16}$ || "$APP_ID" == "wx0000000000000000" ]]; then
  echo "ERROR: WECHAT_APP_ID must be a real 18-character WeChat mobile AppID (wx + 16 letters/digits)." >&2
  exit 1
fi

if [[ ! "$LINK_HOST" =~ ^[A-Za-z0-9.-]+$ || "$LINK_HOST" == "example.invalid" ]]; then
  echo "ERROR: WECHAT_UNIVERSAL_LINK_HOST must be a real host name without scheme or path." >&2
  exit 1
fi

printf 'WECHAT_APP_ID = %s\nWECHAT_UNIVERSAL_LINK_HOST = %s\n' "$APP_ID" "$LINK_HOST" > "$CONFIG_FILE"
echo "WeChat native payment configuration prepared from repository variables."
