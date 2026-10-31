#!/usr/bin/env bash
# health_check.sh — SMS Health Monitor
# Project: pfg-sms-monitor

set -euo pipefail

# ── Database ─────────────────────────────────────────────
DB_CONTAINER="pfg-postgres"
DB_USER="pfg"
DB_NAME="pfg_monitor"

# ── Notification (ntfy) ───────────────────────────────────
NTFY_SERVER="${NTFY_SERVER:-}"
NTFY_TOPIC="${NTFY_TOPIC:-}"

# ── Services ─────────────────────────────────────────────
declare -A SERVICES
SERVICES["SMS Gateway"]="https://sms.persiafava.com/webservice/rest/"
SERVICES["SMS Panel"]="https://sms.persiafava.com/login.php"
SERVICES["Magfa Provider"]="https://sms.magfa.com/api/http/sms/v2"

# ── Colors ────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

# save_to_db <service> <status> <http_code> <latency_ms> <message>
save_to_db() {
    local service="$1"
    local status="$2"
    local http_code="$3"
    local latency="$4"
    local message="${5//\'/\'\'}"

    docker exec "$DB_CONTAINER" psql \
        -U "$DB_USER" \
        -d "$DB_NAME" \
        -c "INSERT INTO sms_checks (service, status, http_code, latency_ms, message)
            VALUES ('$service', '$status', $http_code, $latency, '$message');" \
        > /dev/null 2>&1 || true
}

# send_alert <service> <status> <message>
send_alert() {
    [[ -z "$NTFY_SERVER" || -z "$NTFY_TOPIC" ]] && return 0
    curl -s -X POST "$NTFY_SERVER/$NTFY_TOPIC" \
        --noproxy '*' \
        -H "Title: SMS Monitor Alert" \
        -H "Priority: high" \
        -H "Tags: warning" \
        -d "[$1] $2: $3" \
        > /dev/null 2>&1 || true
}

echo "================================"
echo "SMS Health Monitor — $(date)"
echo "================================"

for service in "${!SERVICES[@]}"; do
    url="${SERVICES[$service]}"
    echo -n "Checking $service... "

    start_time=$(date +%s%3N)

    set +e
    http_code=$(curl -s --noproxy '*' \
        --max-time 10 \
        -o /dev/null \
        -w '%{http_code}' \
        "$url" 2>/dev/null)
    curl_exit=$?
    set -e

    end_time=$(date +%s%3N)
    latency=$((end_time - start_time))

    if [[ $curl_exit -ne 0 || "$http_code" == "000" ]]; then
        status="down"
        case $curl_exit in
            6)  message="DNS resolution failed" ;;
            7)  message="Connection refused" ;;
            28) message="Connection timeout" ;;
            35) message="SSL/TLS handshake failed" ;;
            51) message="SSL certificate verification failed (hostname mismatch)" ;;
            60) message="SSL certificate problem (untrusted or expired)" ;;
            *)  message="Connection failed (curl exit $curl_exit)" ;;
        esac
        echo -e "${RED}DOWN${NC} ($message, ${latency}ms)"
        save_to_db "$service" "$status" 0 "$latency" "$message"
        send_alert "$service" "$status" "$message"

    elif [[ "$http_code" =~ ^2 ]]; then
        status="healthy"
        message="HTTP $http_code"
        echo -e "${GREEN}HEALTHY${NC} (HTTP $http_code, ${latency}ms)"
        save_to_db "$service" "$status" "$http_code" "$latency" "$message"

    elif [[ "$http_code" =~ ^3 ]]; then
        status="healthy"
        message="HTTP $http_code (redirect)"
        echo -e "${GREEN}HEALTHY${NC} (HTTP $http_code redirect, ${latency}ms)"
        save_to_db "$service" "$status" "$http_code" "$latency" "$message"

    elif [[ "$http_code" =~ ^4 ]]; then
        status="degraded"
        message="HTTP $http_code (check auth/method)"
        echo -e "${YELLOW}DEGRADED${NC} (HTTP $http_code, ${latency}ms)"
        save_to_db "$service" "$status" "$http_code" "$latency" "$message"
        send_alert "$service" "$status" "$message"

    else
        status="down"
        message="HTTP $http_code (server error)"
        echo -e "${RED}DOWN${NC} (HTTP $http_code, ${latency}ms)"
        save_to_db "$service" "$status" "$http_code" "$latency" "$message"
        send_alert "$service" "$status" "$message"
    fi

done

echo "================================"
