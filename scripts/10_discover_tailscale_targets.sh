#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/10_discover_tailscale_targets-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

log "Discovering Tailscale targets"

have tailscale || partial "tailscale CLI missing; install or log in to Tailscale before continuing"
have python3 || partial "python3 missing; cannot parse tailscale status JSON"

status_json="${SNAPSHOT_DIR}/tailscale-status-${TIMESTAMP}.json"
status_err="${status_json}.err"
if ! tailscale status --json >"$status_json" 2>"$status_err"; then
  cat "$status_err"
  kv "TAILSCALE_STATUS_JSON" "$status_json"
  kv "TAILSCALE_STATUS_ERR" "$status_err"
  partial "tailscale status failed; user action required for Tailscale login or daemon"
fi

if ! candidate_output="$(python3 - "$status_json" <<'PY'
import json
import sys
from pathlib import Path


def peer_record(peer):
    dns = peer.get("DNSName", "").rstrip(".")
    host = peer.get("HostName", "")
    ips = peer.get("TailscaleIPs", [])
    os_name = peer.get("OS", "")
    return {
        "dns": dns,
        "host": host,
        "ip": ips[0] if ips else "",
        "os": os_name,
        "selected_host": dns or (ips[0] if ips else host),
    }


def is_windows_like(peer):
    os_name = peer.get("OS", "").lower()
    host = peer.get("HostName", "").lower()
    dns = peer.get("DNSName", "").lower()
    return (
        os_name.startswith("windows")
        or "windows" in host
        or host.startswith("win")
        or "pc" in host
        or "windows" in dns
    )


status = json.loads(Path(sys.argv[1]).read_text())
online_peers = [
    peer for peer in status.get("Peer", {}).values() if peer.get("Online", False)
]
windows_like = [peer for peer in online_peers if is_windows_like(peer)]
chosen_peers = windows_like or online_peers
candidates = [peer_record(peer) for peer in chosen_peers]

for idx, candidate in enumerate(candidates, 1):
    print(f"CANDIDATE_{idx}_DNS={candidate['dns']}")
    print(f"CANDIDATE_{idx}_HOST={candidate['host']}")
    print(f"CANDIDATE_{idx}_IP={candidate['ip']}")
    print(f"CANDIDATE_{idx}_OS={candidate['os']}")

if candidates:
    chosen = candidates[0]
    print(f"SELECTED_DNS={chosen['dns']}")
    print(f"SELECTED_HOST={chosen['selected_host']}")
    print(f"SELECTED_IP={chosen['ip']}")
else:
    print("NO_CANDIDATES=1")
PY
)"; then
  kv "TAILSCALE_STATUS_JSON" "$status_json"
  partial "Unable to parse tailscale status JSON"
fi

printf '%s\n' "$candidate_output"

selected_dns="$(printf '%s\n' "$candidate_output" | awk -F= '$1 == "SELECTED_DNS" {print substr($0, index($0, "=") + 1); exit}')"
selected_host="$(printf '%s\n' "$candidate_output" | awk -F= '$1 == "SELECTED_HOST" {print substr($0, index($0, "=") + 1); exit}')"
selected_ip="$(printf '%s\n' "$candidate_output" | awk -F= '$1 == "SELECTED_IP" {print substr($0, index($0, "=") + 1); exit}')"

if [ -z "$selected_host" ]; then
  kv "TAILSCALE_STATUS_JSON" "$status_json"
  partial "No online Tailscale target candidates found"
fi

identity_set tailscale.selected_host "$selected_host"
identity_set tailscale.selected_dns_name "$selected_dns"
identity_set tailscale.selected_ip "$selected_ip"

kv "SELECTED_DNS" "$selected_dns"
kv "SELECTED_HOST" "$selected_host"
kv "SELECTED_IP" "$selected_ip"
kv "TAILSCALE_STATUS_JSON" "$status_json"
kv "LOG_FILE" "$log_file"
pass "Tailscale target discovered"
