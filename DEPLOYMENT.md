# PFG SMS Gateway & DNS Health Monitor — Deployment & Operations Guide

**Live Dashboard:** https://ariyasrfz.github.io/sms-gateway-monitor/  
**Repositories:**
- Monitoring Engine & Dashboard: `AriyaSrfZ/sms-gateway-monitor`
- Architecture Board & Wiki Integration: `AriyaSrfZ/sms-gateway-docs`

---

## 1. Architecture Overview

| Component | Location | Role |
| :--- | :--- | :--- |
| **24/7 Monitor Daemon** | `smart-db` (`/home/fersta/sms-gateway-monitor/`) | Runs `monitor_daemon.sh` every 120s via systemd user service (`sms-health-monitor.service`) |
| **Health & DNS Engine** | `notify.sh`, `update_dns_json.py` | Checks HTTP 200 on SMS Gateway REST, Web Panel, and Magfa v2; queries 15 DNS resolvers |
| **Online Dashboard** | GitHub Pages (`index.html`) | Publicly accessible live telemetry & browser-side probe UI |
| **Docs Integration** | `sms-gateway-docs` | Embedded in `docs/Sadra_Magfa_PFG_Architecture_Board.html` (Tab 6 `#view-monitor` + Tab 4 card) and `wiki/index.html` |

---

## 2. Production Deployment (`smart-db`)

The monitor runs inside the datacenter on `smart-db` (`user: fersta`) so probes bypass residential ISP/TUN interference and measure true datacenter connectivity.

- **Service Unit:** `~/.config/systemd/user/sms-health-monitor.service` (enabled with `Linger=yes`)
- **Interval:** `120s` loop via `monitor_daemon.sh`
- **Log File:** `/home/fersta/pfg-notify.log`
- **Legacy Crontab:** Conflicting `*/5` cron entry disabled in favor of systemd.

### Useful Commands
```bash
systemctl --user status sms-health-monitor.service --no-pager
tail -f /home/fersta/pfg-notify.log
```

---

## 3. Key Fixes & Engineering Decisions

### A. Local Docker Port Collision (`docker/docker-compose.yml`)
- **Issue:** `sovereign-proxy.service` binds local `127.0.0.1:5432` and `127.0.0.1:3000` via `socat`, causing `pfg-postgres` container startup failures.
- **Fix:** Remapped host ports to `127.0.0.1:${POSTGRES_PORT:-5433}:5432` and `127.0.0.1:${METABASE_PORT:-3005}:3000`.

### B. Curl Timeout on Mihomo TUN (`health_check.sh`)
- **Issue:** Forced `unset http_proxy` and `--noproxy '*'` routed `curl` through `dev Meta` (Mihomo TUN), causing 5s TLS handshake timeouts.
- **Fix:** Removed forced proxy-unsetting flags so `curl` respects system routing cleanly (`HTTP 200` verified across all 3 endpoints).

### C. DNS False-Alarm Reduction & Systemic Threshold (`notify.sh`)
- **Issue:** Occasional single-packet UDP drops on public resolvers (e.g., `TCI-Backup`, `Begzar`) triggered noisy alerts.
- **Fix:**
  1. Implemented 3-tier resolver verification (`UDP -> TCP retry -> UDP retry`) across 15 resolvers (MCI, TCI Tehran/Backup/Fars, Shecan 1/2, Begzar, Electro 1/2, Bertina, Cloudflare, Google, Quad9, OpenDNS, Level3).
  2. Set `SYSTEMIC_DNS_THRESHOLD=10`: push alerts fire **only** when `unseen_count > 10`. Smaller transient discrepancies are logged as `DNS TOLERATED` without paging.

### D. Workstation Cleanup & Online Integration
- Stopped local `python3 -m http.server 8089` on the workstation (port `8089` freed).
- Integrated the GitHub Pages live monitor into `Sadra_Magfa_PFG_Architecture_Board.html` and `wiki/index.html` in `AriyaSrfZ/sms-gateway-docs`.
