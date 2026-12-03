#!/bin/bash
# 三丰随口记 — 免费签名自动重签脚本
# 免费签名 7 天有效期；本脚本由 launchd 每周触发 3 次，
# 构建 + 无线安装到 iPhone（覆盖安装，数据无损）。
set -u

PROJ="/Users/zhangfeng/sanfeng-suikouji/SanFengVoiceNote.xcodeproj"
SCHEME="SanFengVoiceNote"
DEVICE_ID="00008110-0010746A1E69801E"
LOG="/Users/zhangfeng/sanfeng-suikouji/scripts/resign.log"
STAMP="[$(date '+%Y-%m-%d %H:%M:%S')]"

notify() {
  /usr/bin/osascript -e "display notification \"$1\" with title \"三丰随口记 自动重签\"" 2>/dev/null
}

# 1) 构建（自动签名，免费 Apple ID）
BUILD_OUT=$(xcodebuild -project "$PROJ" -scheme "$SCHEME" \
  -destination "id=$DEVICE_ID" -allowProvisioningUpdates build 2>&1)
if [ $? -ne 0 ]; then
  echo "$STAMP BUILD FAILED" >> "$LOG"
  echo "$BUILD_OUT" | grep -E "error" | tail -5 >> "$LOG"
  notify "构建失败，详见 scripts/resign.log"
  exit 1
fi

# 2) 定位产物
APP_DIR=$(xcodebuild -project "$PROJ" -scheme "$SCHEME" \
  -destination "id=$DEVICE_ID" -showBuildSettings 2>/dev/null \
  | grep -m1 ' BUILT_PRODUCTS_DIR =' | sed 's/.*= //')

# 3) 安装到手机（无线即可，手机开机并连同一 Wi-Fi）
INSTALL_OUT=$(xcrun devicectl device install app --device "$DEVICE_ID" \
  "$APP_DIR/SanFengVoiceNote.app" 2>&1)
if [ $? -eq 0 ]; then
  echo "$STAMP OK — 已重签安装，签名有效期刷新 7 天" >> "$LOG"
else
  echo "$STAMP INSTALL FAILED（手机离线？需开机并连同一 Wi-Fi）" >> "$LOG"
  echo "$INSTALL_OUT" | tail -3 >> "$LOG"
  notify "安装失败：请检查手机是否开机且连同一 Wi-Fi，手动跑一次 scripts/resign.sh"
  exit 1
fi
