#!/usr/bin/env bash
# 启动 usque 提供的原生 WARP HTTP 代理，不依赖 Clash/Mihomo 配置。
#
# WARP_CONFIG_JSON：填写 WARP 仓库 artifact 中的 usque-config.json。
# 不在每次定时任务中重复注册设备，避免 WARP 设备膨胀和注册限流。

set -euo pipefail
export PYTHONIOENCODING=utf-8

USQUE_VERSION="4.2.1"
USQUE_ASSET="usque_${USQUE_VERSION}_linux_amd64.zip"
USQUE_URL="https://github.com/Diniboy1123/usque/releases/download/v${USQUE_VERSION}/${USQUE_ASSET}"
USQUE_SHA256="4117e20695078af9c11edecd1a826c009bbc7ea0b7f64458612b4198910bc313"
PROXY_PORT=7897
WORK_DIR="${RUNNER_TEMP:-/tmp}/usque-warp"
BIN_FILE="${WORK_DIR}/usque"
ARCHIVE_FILE="${WORK_DIR}/${USQUE_ASSET}"
CONFIG_FILE="${WORK_DIR}/config.json"
PID_FILE="${WORK_DIR}/usque.pid"
LOG_FILE="${WORK_DIR}/usque.log"

log() { printf '[setup_warp] %s\n' "$*"; }

fail() {
  log "❌ $*"
  exit 1
}

mkdir -p "${WORK_DIR}"
chmod 700 "${WORK_DIR}"

if [ -z "${WARP_CONFIG_JSON:-}" ]; then
  fail "未设置 Secret WARP_CONFIG_JSON；请填入 WARP artifact 中的 usque-config.json（不是 YAML）"
fi

if [ ! -x "${BIN_FILE}" ]; then
  log "下载并校验 usque ${USQUE_VERSION}"
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 --max-time 120 \
    -o "${ARCHIVE_FILE}.tmp" "${USQUE_URL}" \
    || fail "usque 下载失败"
  printf '%s  %s\n' "${USQUE_SHA256}" "${ARCHIVE_FILE}.tmp" | sha256sum -c - >/dev/null \
    || fail "usque SHA-256 校验失败"
  mv "${ARCHIVE_FILE}.tmp" "${ARCHIVE_FILE}"
  unzip -oq "${ARCHIVE_FILE}" -d "${WORK_DIR}" || fail "usque 解压失败"
  chmod 700 "${BIN_FILE}"
fi

# Secret 只写入本次 runner 的临时目录，权限限制为所有者可读写。
printf '%s' "${WARP_CONFIG_JSON}" > "${CONFIG_FILE}"
chmod 600 "${CONFIG_FILE}"
log "使用 WARP_CONFIG_JSON 中的 usque 配置"

# 只确认 JSON 是对象且包含 usque 所需字段，不输出配置内容。
python3 - "${CONFIG_FILE}" <<'PY' || fail "WARP 配置不是有效的 usque JSON"
import json
import pathlib
import sys

try:
    value = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
except (OSError, ValueError, UnicodeError):
    raise SystemExit(1)
required = {
    "private_key", "endpoint_v4", "endpoint_pub_key", "id", "access_token", "ipv4",
}
if not isinstance(value, dict) or not required <= value.keys():
    raise SystemExit(1)
if any(not isinstance(value[key], str) or not value[key].strip() for key in required):
    raise SystemExit(1)
PY

log "启动原生 WARP HTTP 代理（127.0.0.1:${PROXY_PORT}）"
nohup "${BIN_FILE}" --config "${CONFIG_FILE}" l4-http-proxy \
  --bind 127.0.0.1 --port "${PROXY_PORT}" --system-dns \
  > "${LOG_FILE}" 2>&1 &
echo $! > "${PID_FILE}"

deadline=$((SECONDS + 90))
while ((SECONDS < deadline)); do
  if ! kill -0 "$(cat "${PID_FILE}")" 2>/dev/null; then
    fail "usque 进程在代理就绪前退出"
  fi
  if curl -q -fsS --connect-timeout 10 --max-time 15 --proxy "http://127.0.0.1:${PROXY_PORT}" \
      --noproxy '' -o /dev/null https://www.gstatic.com/generate_204 2>/dev/null; then
    log "WARP 代理已就绪"
    exit 0
  fi
  sleep 2
done

fail "WARP 代理健康检查超时"
