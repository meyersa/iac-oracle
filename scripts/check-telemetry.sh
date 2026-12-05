#!/usr/bin/env bash
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d -t iac-oracle-telemetry.XXXXXX)"
network="${scratch##*/}"

cleanup() {
  podman rm --force --ignore "$network-loki" "$network-mimir" >/dev/null 2>&1 || true
  podman network rm "$network" >/dev/null 2>&1 || true
  rm -rf -- "$scratch"
}
trap cleanup EXIT

podman network create --internal "$network" >/dev/null
for name in loki mimir; do
  image="$(sed -n 's/^Image=//p' "$repo/quadlets/observability/$name.container")"
  cp "$repo/config/$name/config.yaml" "$scratch/$name.yaml"
  podman run --detach --name "$network-$name" --network "$network:alias=$name" \
    --volume "$scratch/$name.yaml:/checks/config.yaml:ro,Z" \
    --tmpfs "/$name:rw,mode=1777" "$image" -config.file=/checks/config.yaml >/dev/null
done

client="$(sed -n 's/^Image=//p' "$repo/quadlets/applications/ivt-py.container")"
if ! podman run --rm -i --network "$network" --entrypoint python3 "$client" - <<'PY'
from time import monotonic, sleep
from urllib.request import urlopen

pending = {"Loki": "http://loki:3100/ready", "Mimir": "http://mimir:9009/ready"}
deadline = monotonic() + 60
while pending and monotonic() < deadline:
    for name, endpoint in list(pending.items()):
        try:
            with urlopen(endpoint, timeout=2) as response:
                if response.status == 200:
                    print(f"{name} reported ready.")
                    del pending[name]
        except OSError:
            continue
    if pending:
        sleep(1)
if pending:
    raise SystemExit(f"Services did not become ready: {', '.join(pending)}")
PY
then
  for name in loki mimir; do
    podman logs --tail 25 "$network-$name" >&2
  done
  exit 1
fi
