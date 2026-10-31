#!/usr/bin/env bash
# notify.sh — send alert via ntfy
# Usage: ./notify.sh "title" "message" [priority]

set -euo pipefail

NTFY_SERVER="${NTFY_SERVER:-}"
NTFY_TOPIC="${NTFY_TOPIC:-}"

if [[ -z "$NTFY_SERVER" || -z "$NTFY_TOPIC" ]]; then
    echo "[notify] NTFY_SERVER or NTFY_TOPIC not set, skipping alert." >&2
    exit 0
fi

TITLE="${1:-Alert}"
MESSAGE="${2:-No message}"
PRIORITY="${3:-default}"

curl -s --max-time 10 \
    -H "Title: ${TITLE}" \
    -H "Priority: ${PRIORITY}" \
    -d "${MESSAGE}" \
    "${NTFY_SERVER}/${NTFY_TOPIC}" > /dev/null
