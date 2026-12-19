#!/usr/bin/env bash
set -euo pipefail

# Image Builder copies this checkout into the disposable guest.
exec >/dev/ttyS0 2>&1
trap 'printf "IAC_VM_CHECKOUT_FAILED\n"' ERR
printf 'IAC_VM_CHECKOUT_STARTED\n'
services=(traefik ivt-py mongodb loki mimir)

oracle_workloads_ready() {
  systemctl is-active --quiet oracle-workloads.target || return 1
  for service in "${services[@]}"; do
    systemctl is-active --quiet "$service.service" || return 1
  done
  [[ $(podman inspect --format '{{.State.Health.Status}}' oracle-mongodb) == healthy ]] || return 1
  curl --silent --fail --max-time 3 http://127.0.0.1:3100/ready >/dev/null || return 1
  curl --silent --fail --max-time 3 http://127.0.0.1:9009/ready >/dev/null || return 1
  local response
  response=$(curl --silent --fail --insecure --max-time 3 \
    --resolve ivt-py.back.example.test:443:127.0.0.1 https://ivt-py.back.example.test/) || return 1
  [[ "$response" == *Hostname:* ]]
}

for ((attempt=0; attempt<90; attempt++)); do
  if oracle_workloads_ready; then
    before=$(systemctl show --property=NRestarts "${services[@]/%/.service}")
    sleep 5
    oracle_workloads_ready
    after=$(systemctl show --property=NRestarts "${services[@]/%/.service}")
    [[ "$before" == "$after" ]]
    podman ps --format '{{.Names}} {{.Status}}'
    printf 'IAC_VM_CHECKOUT_PASSED\n'
    exit 0
  fi
  sleep 4
done
systemctl --no-pager --full status "${services[@]/%/.service}" || true
podman ps -a --format '{{.Names}} {{.Status}}'
false
