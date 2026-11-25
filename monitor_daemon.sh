#!/usr/bin/env bash
# ==============================================================================
# monitor_daemon.sh — Continuous SMS Health & DNS Monitor Loop
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INTERVAL="${MONITOR_INTERVAL:-120}"

echo "[$(date '+%Y-%m-%d %H:%M:%S')] SMS Health Monitor Daemon started (interval: ${INTERVAL}s)..."

while true; do
  "${SCRIPT_DIR}/notify.sh" || echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARN: notify.sh cycle exited with error"
  sleep "${INTERVAL}"
done
