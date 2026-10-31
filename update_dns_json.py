#!/usr/bin/env python3
import sys
import json
import datetime

tehran_tz = datetime.timezone(datetime.timedelta(hours=3, minutes=30))
now_str = datetime.datetime.now(tehran_tz).strftime('%Y-%m-%d %H:%M:%S')

raw_data = sys.stdin.read()
resolvers = []
for line in raw_data.strip().splitlines():
    if not line:
        continue
    parts = line.split('|')
    if len(parts) >= 5:
        resolvers.append({
            "isp_name": parts[0],
            "dns_server": parts[1],
            "resolved_ip": parts[2],
            "status": parts[3],
            "message": parts[4],
            "checked_at": now_str
        })

output = {
    "domain": "sms.persiafava.com",
    "expected_ip": "185.49.84.46",
    "updated_at": now_str,
    "resolvers": resolvers
}

target = sys.argv[1] if len(sys.argv) > 1 else "dns_status.json"
if not resolvers:
    sys.exit(0)

import os
tmp_target = f"{target}.tmp"
with open(tmp_target, "w", encoding="utf-8") as f:
    json.dump(output, f, indent=2)
os.replace(tmp_target, target)
