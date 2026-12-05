#!/bin/bash
# 三丰随口记 — 免费签名自动重签脚本（CodeBuddy 自动化专用）
# 用法: resign.sh [night|day|renew]
#   night  凌晨场
#   day    上午场（今天已成功则跳过）
#   renew  内部模式：到期后由后台预约任务触发，立即重建安装
#
# 策略：不主动撤销证书。有效期充足时跳过；临近到期（≤24h）时预约一个后台任务，
#       在过期后 60 秒重建，让 Xcode 自动签发新的 7 天证书，停机约 1 分钟。
#       日志只报实际到期时间，不再误报“刷新 7 天”。
set -u

MODE="${1:-day}"
ROOT="/Users/zhangfeng/sanfeng-suikouji"
PROJ="$ROOT/SanFengVoiceNote.xcodeproj"
SCHEME="SanFengVoiceNote"
DEVICE_ID="00008110-0010746A1E69801E"
LOG="$ROOT/scripts/resign.log"
STATE="$ROOT/scripts/sign_state"
SCHEDULE_FILE="$ROOT/scripts/.renew_scheduled"
BUNDLE_ID="com.zhangfeng.SanFengVoiceNote"
SCHEDULE_AHEAD=$((24 * 3600))
BUFFER=60
TODAY="$(date '+%Y-%m-%d')"
STAMP="[$(date '+%Y-%m-%d %H:%M:%S')]"

log() { echo "$STAMP $*" >> "$LOG"; }
set_state() { echo "$1 $TODAY" > "$STATE"; }
get_state() { [ -f "$STATE" ] && cat "$STATE" || echo "NONE"; }
fmt_date() { date -r "$1" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null; }

notify() {
  /usr/bin/osascript -e "display notification \"$1\" with title \"三丰随口记 签名续期\"" 2>/dev/null
}

# 返回当前 App 描述文件的到期时间（epoch 秒）；找不到返回 1
get_expiry_epoch() {
  local profile="" f name exp
  for f in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.mobileprovision; do
    [ -f "$f" ] || continue
    name="$(security cms -D -i "$f" 2>/dev/null | plutil -extract Name raw -o - - 2>/dev/null)"
    case "$name" in
      *"$BUNDLE_ID"*) profile="$f"; break ;;
    esac
  done
  [ -n "$profile" ] || return 1
  exp="$(security cms -D -i "$profile" 2>/dev/null | plutil -extract ExpirationDate raw -o - - 2>/dev/null)"
  [ -n "$exp" ] || return 1
  date -u -j -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s 2>/dev/null
}

fail() {
  local label="$1" reason="$2"
  if [ "$label" = "night" ]; then
    set_state "FAIL_NIGHT"
  else
    set_state "FAIL_DAY"
    notify "签名续期失败（${label}）：${reason}，请查看 scripts/resign.log 或手动重试"
  fi
}

build_and_install() {
  local label="$1"
  local BUILD_OUT APP_DIR INSTALL_OUT new_expiry

  log "BUILD START ($label)"
  BUILD_OUT=$(xcodebuild -project "$PROJ" -scheme "$SCHEME" \
    -destination "id=$DEVICE_ID" -allowProvisioningUpdates build 2>&1)
  if [ $? -ne 0 ]; then
    log "BUILD FAILED ($label)"
    echo "$BUILD_OUT" | grep -E "error" | tail -5 >> "$LOG"
    fail "$label" "构建失败（手机离线？需开机并连同一 Wi-Fi）"
    return 1
  fi

  APP_DIR=$(xcodebuild -project "$PROJ" -scheme "$SCHEME" \
    -destination "id=$DEVICE_ID" -showBuildSettings 2>/dev/null \
    | grep -m1 ' BUILT_PRODUCTS_DIR =' | sed 's/.*= //')

  INSTALL_OUT=$(xcrun devicectl device install app --device "$DEVICE_ID" \
    "$APP_DIR/SanFengVoiceNote.app" 2>&1)
  if [ $? -eq 0 ]; then
    set_state "OK"
    new_expiry="$(get_expiry_epoch || echo 0)"
    log "OK ($label) — 安装成功；描述文件到期 $(fmt_date "$new_expiry")"
    return 0
  else
    log "INSTALL FAILED ($label)（手机离线？需开机并连同一 Wi-Fi）"
    echo "$INSTALL_OUT" | tail -3 >> "$LOG"
    fail "$label" "安装失败（手机可能未开机/未连同一 Wi-Fi）"
    return 1
  fi
}

# 预约后台任务：睡到过期后 BUFFER 秒，再以 renew 模式重建
schedule_renew() {
  local expiry="$1" wake_at pid sleep_secs old_expiry="" old_pid=""
  wake_at=$((expiry + BUFFER))

  if [ -f "$SCHEDULE_FILE" ]; then
    read -r old_expiry old_pid < "$SCHEDULE_FILE" || true
    if [ "$old_expiry" = "$expiry" ] && [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
      log "PENDING — 已预约 $(fmt_date "$wake_at") 重建（PID ${old_pid}），不重复预约"
      return 0
    fi
  fi

  sleep_secs=$((wake_at - $(date +%s)))
  [ "$sleep_secs" -lt 1 ] && sleep_secs=1
  nohup bash -c "sleep $sleep_secs; rm -f '$SCHEDULE_FILE'; exec bash '$ROOT/scripts/resign.sh' renew" \
    >> "$LOG" 2>&1 &
  pid=$!
  echo "$expiry $pid" > "$SCHEDULE_FILE"
  log "SCHEDULED — 有效期至 $(fmt_date "$expiry")，已预约 $(fmt_date "$wake_at") 自动重建（PID ${pid}）"
}

# ---- day 模式：今天已成功 → 直接跳过 ----
if [ "$MODE" = "day" ] && [ "$(get_state)" = "OK $TODAY" ]; then
  log "SKIPPED — 今天已成功续签，上午场跳过"
  exit 0
fi

# ---- renew 模式：后台预约触发，立即重建 ----
if [ "$MODE" = "renew" ]; then
  rm -f "$SCHEDULE_FILE"
  build_and_install "renew(scheduled)"
  exit $?
fi

# ---- 有效期检查 ----
EXPIRY="$(get_expiry_epoch || echo 0)"
if [ "$EXPIRY" -eq 0 ]; then
  log "WARN — 未找到 $BUNDLE_ID 的描述文件，按兜底立即重建"
  build_and_install "$MODE"
  exit $?
fi

REMAIN=$((EXPIRY - $(date +%s)))
if [ "$REMAIN" -gt "$SCHEDULE_AHEAD" ]; then
  log "SKIPPED — 有效期至 $(fmt_date "$EXPIRY")（剩余 $((REMAIN / 3600)) 小时），无需重建"
  exit 0
fi
if [ "$REMAIN" -gt 0 ]; then
  schedule_renew "$EXPIRY" "$REMAIN"
  exit 0
fi

log "EXPIRED — 有效期已于 $(fmt_date "$EXPIRY") 结束，立即重建"
build_and_install "$MODE"
exit $?
