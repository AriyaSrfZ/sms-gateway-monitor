#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${ENV_FILE:-${HOME}/.pfg-monitor.env}"
LOG_FILE="${LOG_FILE:-${HOME}/pfg-notify.log}"
JSON_FILE="${SCRIPT_DIR}/dns_status.json"
DNS_STATE_DIR="${HOME}/.pfg-dns-state"
TIMEOUT=10

mkdir -p "${DNS_STATE_DIR}"

declare -A SERVICES=(
  ["SMS Gateway"]="https://sms.persiafava.com/webservice/rest/"
  ["SMS Panel"]="https://sms.persiafava.com/login.php"
  ["Magfa Provider"]="https://sms.magfa.com/api/http/sms/v2"
)

NTFY_SERVER=""
NTFY_TOPIC=""
[[ -f "${ENV_FILE}" ]] && source "${ENV_FILE}"

NTFY_URL="${NTFY_URL:-}"
if [[ -z "${NTFY_URL}" && -n "${NTFY_SERVER:-}" && -n "${NTFY_TOPIC:-}" ]]; then
  NTFY_URL="${NTFY_SERVER}/${NTFY_TOPIC}"
fi
NTFY_URL="${NTFY_URL:-https://ntfy.sh/HealthAlerts}"

timestamp() { TZ='Asia/Tehran' date '+%Y-%m-%d %H:%M:%S'; }
log()       { echo "[$(timestamp)] $*" >> "${LOG_FILE}"; }

notify() {
  local title="$1" msg="$2" priority="${3:-high}" tags="${4:-warning}"
  local url="${NTFY_URL:-}"
  [[ -z "${url}" ]] && return 0

  if ! curl -s --max-time 5 \
    -H "Title: ${title}" \
    -H "Priority: ${priority}" \
    -H "Tags: ${tags}" \
    -d "${msg}" \
    "${url}" > /dev/null 2>&1; then
    local proxy="${HTTP_PROXY:-${PROXY_URL:-}}"
    if [[ -n "${proxy}" ]]; then
      curl -s --max-time 5 -x "${proxy}" \
        -H "Title: ${title}" \
        -H "Priority: ${priority}" \
        -H "Tags: ${tags}" \
        -d "${msg}" \
        "${url}" > /dev/null 2>&1 || true
    fi
  fi
}

check_service() {
  local name="$1" url="$2"
  local start end elapsed http_code status
  local svc_key="${name// /_}"
  local alert_file="${DNS_STATE_DIR}/svc_${svc_key}.alerted"

  start=$(date +%s%3N)
  http_code=$(curl -s -o /dev/null -w "%{http_code}" \
    --connect-timeout 5 --max-time "${TIMEOUT}" -L "${url}" 2>/dev/null || echo "000")
  end=$(date +%s%3N)
  elapsed=$(( end - start ))

  # Quick retry on transient failure to prevent false alarms
  if [[ "${http_code}" == "000" || "${http_code}" =~ ^5 ]]; then
    sleep 2
    start=$(date +%s%3N)
    http_code=$(curl -s -o /dev/null -w "%{http_code}" \
      --connect-timeout 5 --max-time "${TIMEOUT}" -L "${url}" 2>/dev/null || echo "000")
    end=$(date +%s%3N)
    elapsed=$(( end - start ))
  fi

  if   [[ "${http_code}" == "000" ]];       then status="DOWN"
  elif [[ "${http_code}" =~ ^[23] ]];       then status="OK"
  else                                           status="WARN"
  fi

  log "${name}: ${status} (HTTP ${http_code}, ${elapsed}ms)"

  if [[ "${status}" != "OK" ]]; then
    local now_ts last_alert=0
    now_ts=$(date +%s)
    [[ -f "$alert_file" ]] && last_alert=$(cat "$alert_file" 2>/dev/null || echo 0)
    if (( last_alert == 0 )) || (( now_ts - last_alert >= 3600 )); then
      notify "⚠️ SMS Monitor" "${name} is ${status} — HTTP ${http_code} after ${elapsed}ms" "high" "warning"
      echo "$now_ts" > "$alert_file"
    fi
  else
    if [[ -f "$alert_file" ]]; then
      notify "✅ SMS Monitor Recovered" "${name} is OK (HTTP ${http_code}, ${elapsed}ms)" "low" "white_check_mark"
      rm -f "$alert_file"
    fi
  fi
}

# ── DNS / IP Resolution Check ──────────────────────────────────────
DNS_DOMAIN="${GATEWAY_DOMAIN:-sms.persiafava.com}"
DNS_EXPECTED_IP="${GATEWAY_EXPECTED_IP:-185.49.84.46}"
DNS_TIMEOUT=3
# Alert ONLY if MORE THAN 10 resolvers failed to see target IP
SYSTEMIC_DNS_THRESHOLD=10

declare -A DNS_SERVERS=(
  ["TCI-Tehran"]="217.218.155.155"
  ["TCI-Backup"]="217.218.127.127"
  ["TCI-Fars"]="2.189.242.10"
  ["MCI-Data"]="194.225.62.80"
  ["Shecan-1"]="178.22.122.100"
  ["Shecan-2"]="185.51.200.2"
  ["Begzar"]="185.55.226.26"
  ["Electro-1"]="78.157.42.101"
  ["Electro-2"]="78.157.42.100"
  ["Bertina-NS"]="185.88.152.12"
  ["Cloudflare"]="1.1.1.1"
  ["Google"]="8.8.8.8"
  ["Quad9"]="9.9.9.9"
  ["OpenDNS"]="208.67.222.222"
  ["Level3"]="4.2.2.4"
)

# Robust resolver query: UDP -> TCP retry -> UDP retry to prevent false timeout
query_resolver() {
  local dns_ip="$1"
  local bind_opt=("$@")
  bind_opt=("${bind_opt[@]:1}")

  local ans=""
  ans=$(dig "${bind_opt[@]}" @"$dns_ip" "$DNS_DOMAIN" A +short \
    +time=$DNS_TIMEOUT +tries=2 2>/dev/null \
    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' \
    | head -n 1 || true)

  if [[ -z "$ans" ]]; then
    sleep 1
    # Try TCP fallback to eliminate UDP packet loss false positives
    ans=$(dig "${bind_opt[@]}" @"$dns_ip" "$DNS_DOMAIN" A +short \
      +time=4 +tcp 2>/dev/null \
      | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' \
      | head -n 1 || true)
  fi

  if [[ -z "$ans" ]]; then
    ans=$(dig "${bind_opt[@]}" @"$dns_ip" "$DNS_DOMAIN" A +short \
      +time=4 +tries=2 2>/dev/null \
      | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' \
      | head -n 1 || true)
  fi

  echo "$ans"
}

check_dns_resolution() {
  local unseen_isps=()
  local telemetry_lines=()
  local total_resolvers=${#DNS_SERVERS[@]}

  local physical_ip bind_opt=()
  physical_ip=$(ip -4 route show table main default 2>/dev/null | grep -oP 'src \K[0-9.]+' | head -n 1 || true)
  [[ -n "${physical_ip}" ]] && bind_opt=(-b "${physical_ip}")

  for isp in "${!DNS_SERVERS[@]}"; do
    local dns_ip="${DNS_SERVERS[$isp]}"
    local resolved
    resolved=$(query_resolver "$dns_ip" "${bind_opt[@]}")

    local rec_status="ok"
    local rec_msg="Resolved correctly"

    if [[ -z "$resolved" ]]; then
      rec_status="timeout"
      rec_msg="Resolver timed out"
      unseen_isps+=("$isp ($dns_ip): TIMEOUT")
    elif [[ "$resolved" != "$DNS_EXPECTED_IP" ]]; then
      rec_status="mismatch"
      rec_msg="Got $resolved, expected $DNS_EXPECTED_IP"
      unseen_isps+=("$isp ($dns_ip): MISMATCH (got $resolved, expected $DNS_EXPECTED_IP)")
    fi

    telemetry_lines+=("${isp}|${dns_ip}|${resolved:-TIMEOUT}|${rec_status}|${rec_msg}")
  done

  # Always update telemetry JSON for dashboard
  if [[ -f "${SCRIPT_DIR}/update_dns_json.py" ]]; then
    printf "%s\n" "${telemetry_lines[@]}" | python3 "${SCRIPT_DIR}/update_dns_json.py" "${JSON_FILE}" 2>/dev/null || true
  fi

  local unseen_count=${#unseen_isps[@]}
  local alert_file="${DNS_STATE_DIR}/systemic_dns.alerted"

  # Alert ONLY if MORE THAN 10 resolvers failed to see target IP
  if (( unseen_count > SYSTEMIC_DNS_THRESHOLD )); then
    local now_ts last_alert=0
    now_ts=$(date +%s)
    [[ -f "$alert_file" ]] && last_alert=$(cat "$alert_file" 2>/dev/null || echo 0)

    if (( last_alert == 0 )) || (( now_ts - last_alert >= 3600 )); then
      local alert_title="🚨 CRITICAL: DNS Outage on ${DNS_DOMAIN} (${unseen_count}/${total_resolvers} Unseen)"
      local msg="Critical DNS propagation drop for ${DNS_DOMAIN}!
Expected IP: ${DNS_EXPECTED_IP}
More than 10 resolvers (${unseen_count}/${total_resolvers}) cannot see the gateway IP!

Failed/Unseen Resolvers:
$(printf '• %s\n' "${unseen_isps[@]}")"

      notify "${alert_title}" "${msg}" "urgent" "rotating_light,dns"
      echo "$now_ts" > "$alert_file"
      log "DNS SYSTEMIC ALERT SENT — ${unseen_count}/${total_resolvers} resolvers did not see ${DNS_EXPECTED_IP}"
    else
      log "DNS SYSTEMIC ALERT PERSISTS — ${unseen_count}/${total_resolvers} unseen, suppressed (alerted $(( (now_ts - last_alert) / 60 ))m ago)"
    fi

  else
    # 10 or fewer unseen: within tolerated threshold
    if [[ -f "$alert_file" ]]; then
      local rec_msg="✅ DNS Propagation Recovered for ${DNS_DOMAIN}:
Systemic outage cleared. Currently ${unseen_count}/${total_resolvers} unseen (tolerated threshold <= ${SYSTEMIC_DNS_THRESHOLD})."
      notify "✅ DNS Resolved" "${rec_msg}" "low" "white_check_mark,dns"
      rm -f "$alert_file"
      log "DNS RECOVERY — Systemic outage recovered. Unseen: ${unseen_count}/${total_resolvers}"
    fi

    if (( unseen_count > 0 )); then
      log "DNS TOLERATED — ${unseen_count}/${total_resolvers} resolvers did not see ${DNS_EXPECTED_IP} (threshold is >${SYSTEMIC_DNS_THRESHOLD}). Push alert suppressed."
    else
      log "DNS OK — all ${total_resolvers} active ISPs resolved ${DNS_DOMAIN} to ${DNS_EXPECTED_IP}"
    fi
  fi
}

log "--- notify check start ---"
for name in "SMS Gateway" "SMS Panel" "Magfa Provider"; do
  check_service "${name}" "${SERVICES[${name}]}"
done
check_dns_resolution
log "--- notify check end ---"
