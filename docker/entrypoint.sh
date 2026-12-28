#!/bin/sh
# 容器入口：支持 --init / --check / --claim / --schedule，其余参数直接透传 yys_daily.py
set -eu

SCRIPT="${YYS_SCRIPT:-/app/yys_daily.py}"
CONFIG_FILE="${YYS_CONFIG:-/config/config.json}"
PYTHON_BIN="${PYTHON_BIN:-python3}"
CONFIG_CREATED=0

run_py() {
  "$PYTHON_BIN" "$SCRIPT" --config "$CONFIG_FILE" "$@"
}

ensure_config() {
  if [ ! -f "$CONFIG_FILE" ]; then
    mkdir -p "$(dirname "$CONFIG_FILE")"
    run_py --init
    CONFIG_CREATED=1
    echo "首次运行：已生成空白配置 $CONFIG_FILE"
    echo "请按说明填写已登录浏览器的凭证，再执行 --check 验证。"
  fi
}

next_delay_seconds() {
  "$PYTHON_BIN" -c '
from datetime import datetime, timedelta, timezone
import os
tz = timezone(timedelta(hours=8))
hh, mm = (int(x) for x in os.environ.get("YYS_RUN_TIME", "00:10").split(":"))
now = datetime.now(tz)
target = now.replace(hour=hh, minute=mm, second=0, microsecond=0)
if target <= now:
    target += timedelta(days=1)
print(int((target - now).total_seconds()))
'
}

schedule_loop() {
  while :; do
    if [ -n "${YYS_INTERVAL_SECONDS:-}" ]; then
      echo "[$(date '+%F %T')] 间隔模式：${YYS_INTERVAL_SECONDS} 秒后执行 --claim"
      sleep "$YYS_INTERVAL_SECONDS"
    else
      delay=$(next_delay_seconds)
      echo "[$(date '+%F %T')] 下次执行倒计时 ${delay} 秒（北京时间 ${YYS_RUN_TIME:-00:10}）"
      sleep "$delay"
    fi
    echo "[$(date '+%F %T')] 开始执行 --claim"
    run_py --claim || echo "[$(date '+%F %T')] 本次执行失败（退出码 $?），将按计划继续" >&2
  done
}

ensure_config

MODE="${1:-}"
case "$MODE" in
  --schedule|schedule)
    if [ "$CONFIG_CREATED" = 1 ]; then
      echo "注意：当前为空白配置，填写凭证后请重启容器以立即生效。"
    fi
    schedule_loop
    ;;
  --init)
    # 空白配置已由 ensure_config 生成时无需重复执行；已存在时也不当作错误
    if [ "$CONFIG_CREATED" = 0 ]; then
      echo "配置文件已存在，未覆盖：$CONFIG_FILE"
    fi
    ;;
  --check|--claim)
    if [ "$CONFIG_CREATED" = 1 ]; then
      exit 0
    fi
    run_py "$MODE"
    ;;
  "")
    if [ "$CONFIG_CREATED" = 1 ]; then
      exit 0
    fi
    run_py --claim
    ;;
  *)
    if [ "$CONFIG_CREATED" = 1 ]; then
      exit 0
    fi
    run_py "$@"
    ;;
esac
