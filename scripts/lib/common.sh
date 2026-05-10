#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
LOG_DIR="${KIT_ROOT}/logs"
SNAPSHOT_DIR="${KIT_ROOT}/snapshots"
REPORT_DIR="${KIT_ROOT}/reports"
CONFIG_DIR="${KIT_ROOT}/config"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

mkdir -p "$LOG_DIR" "$SNAPSHOT_DIR" "$REPORT_DIR" "$CONFIG_DIR"

log() {
  printf '[%s] %s\n' "$(date -Iseconds)" "$*"
}

die() {
  log "ERROR: $*"
  printf 'RESULT=FAIL\n'
  exit 1
}

partial() {
  log "PARTIAL: $*"
  printf 'RESULT=PARTIAL\n'
  exit 0
}

pass() {
  log "PASS: $*"
  printf 'RESULT=PASS\n'
  exit 0
}

have() {
  command -v "$1" >/dev/null 2>&1
}

snapshot_command() {
  local name="$1"
  shift
  local out="${SNAPSHOT_DIR}/${name}-${TIMESTAMP}.txt"
  "$@" >"$out" 2>&1 || true
  printf '%s\n' "$out"
}

kv() {
  local key="$1"
  local value="$2"
  printf '%s=%s\n' "$key" "$value"
}

identity_set() {
  python3 "${SCRIPT_DIR}/identity.py" set "$@"
}

identity_get() {
  python3 "${SCRIPT_DIR}/identity.py" get "$@"
}
