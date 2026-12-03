#!/bin/bash
# 三丰随口记 — 免费签名自动重签脚本（CodeBuddy 自动化专用）
# 用法: resign.sh [night|day]
#   night  凌晨场：执行重签；成功记 OK，失败记 FAIL_NIGHT（不打扰用户，等上午补救）
#   day    上午场（默认）：若今天凌晨已成功则跳过；否则执行；连续两次失败才弹系统通知
# 免费签名 7 天有效期，覆盖安装数据无损。
set -u

MODE="${1:-day}"
PROJ="/Users/zhangfeng/sanfeng-suikouji/SanFengVoiceNote.xcodeproj"
SCHEME="SanFengVoiceNote"
DEVICE_ID="00008110-0010746A1E69801E"
LOG="/Users/zhangfeng/sanfeng-suikouji/scripts/resign.log"
STATE="/Users/zhangfeng/sanfeng-suikouji/scripts/sign_state"
TODAY="$(date '+%Y-%m-%d')"
STAMP="[$(date '+%Y-%m-%d %H:%M:%S')]"

set_state() { echo "$1 $TODAY" > "$STATE"; }
get_state() { [ -f "$STATE" ] && cat "$STATE" || echo "NONE"; }

notify() {
  /usr/bin/osascript -e "display notification \"$1\" with title \"三丰随口记 签名续期\"" 2>/dev/null
}

# ---- day 模式：今天凌晨已成功 → 直接跳过 ----
if [ "$MODE" = "day" ] && [ "$(get_state)" = "OK $TODAY" ]; then
  echo "$STAMP SKIPPED — 今天凌晨已成功续签，上午场跳过" >> "$LOG"
  exit 0
fi

# ---- 构建 ----
BUILD_OUT=$(xcodebuild -project "$PROJ" -scheme "$SCHEME" \
  -destination "id=$DEVICE_ID" -allowProvisioningUpdates build 2>&1)
if [ $? -ne 0 ]; then
  echo "$STAMP BUILD FAILED ($MODE)" >> "$LOG"
  echo "$BUILD_OUT" | grep -E "error" | tail -5 >> "$LOG"
  if [ "$MODE" = "day" ]; then
    set_state "FAIL_DAY"
    notify "连续两次重签失败（凌晨+上午均构建失败），请查看 scripts/resign.log 或手动重试"
  else
    set_state "FAIL_NIGHT"
  fi
  exit 1
fi

# ---- 定位产物并安装 ----
APP_DIR=$(xcodebuild -project "$PROJ" -scheme "$SCHEME" \
  -destination "id=$DEVICE_ID" -showBuildSettings 2>/dev/null \
  | grep -m1 ' BUILT_PRODUCTS_DIR =' | sed 's/.*= //')

INSTALL_OUT=$(xcrun devicectl device install app --device "$DEVICE_ID" \
  "$APP_DIR/SanFengVoiceNote.app" 2>&1)
if [ $? -eq 0 ]; then
  set_state "OK"
  echo "$STAMP OK ($MODE) — 签名有效期刷新 7 天" >> "$LOG"
else
  echo "$STAMP INSTALL FAILED ($MODE)（手机离线？需开机并连同一 Wi-Fi）" >> "$LOG"
  echo "$INSTALL_OUT" | tail -3 >> "$LOG"
  if [ "$MODE" = "day" ]; then
    set_state "FAIL_DAY"
    notify "连续两次重签失败（手机可能未开机/未连同一 Wi-Fi），请手动跑 scripts/resign.sh"
  else
    set_state "FAIL_NIGHT"
  fi
  exit 1
fi
