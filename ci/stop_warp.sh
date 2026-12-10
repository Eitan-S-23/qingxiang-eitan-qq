#!/usr/bin/env bash
# 停止本轮由 setup_warp.sh 启动的 usque，并删除临时 WARP 凭据。

set -euo pipefail
WORK_DIR="${RUNNER_TEMP:-/tmp}/usque-warp"
PID_FILE="${WORK_DIR}/usque.pid"

if [ -s "${PID_FILE}" ]; then
  pid="$(cat "${PID_FILE}")"
  if [[ "${pid}" =~ ^[0-9]+$ ]] && kill -0 "${pid}" 2>/dev/null; then
    kill "${pid}" 2>/dev/null || true
    for _ in {1..10}; do
      kill -0 "${pid}" 2>/dev/null || break
      sleep 1
    done
    kill -9 "${pid}" 2>/dev/null || true
  fi
fi

# 不回显内容；runner 结束时也会清理 RUNNER_TEMP。
rm -f -- "${WORK_DIR}/config.json" "${WORK_DIR}/usque.log" \
  "${WORK_DIR}/usque.pid" "${WORK_DIR}/usque_${USQUE_VERSION:-4.2.1}_linux_amd64.zip"
