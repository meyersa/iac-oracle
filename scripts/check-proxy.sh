#!/usr/bin/env bash
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d -t iac-oracle-proxy.XXXXXX)"
network="${scratch##*/}"
app="$network-ivt"
proxy="$network-traefik"

cleanup() {
  podman rm --force --ignore "$proxy" "$app" >/dev/null 2>&1 || true
  podman network rm "$network" >/dev/null 2>&1 || true
  rm -rf -- "$scratch"
}
trap cleanup EXIT

# Exercise the deployed route template with dummy domains and Traefik's local TLS certificate.
sed -e 's/${FRONTEND_DOMAIN}/frontend.example.test/g' \
    -e 's/${BACKEND_DOMAIN}/backend.example.test/g' \
    -e 's/^      tls:$/      tls: {}/' \
    -e '/^        certResolver: letsencrypt$/d' \
    "$repo/config/traefik/routes.yaml.template" > "$scratch/routes.yaml"

app_image="$(sed -n 's/^Image=//p' "$repo/quadlets/applications/ivt-py.container")"
proxy_image="$(sed -n 's/^Image=//p' "$repo/quadlets/ingress/traefik.container")"
podman network create --internal "$network" >/dev/null
podman run --detach --name "$app" --network "$network:alias=ivt-py" "$app_image" >/dev/null
podman run --detach --name "$proxy" --network "$network:alias=traefik" \
  --volume "$scratch:/config:ro,Z" "$proxy_image" \
  --entrypoints.websecure.address=:443 --entrypoints.apisecure.address=:8443 \
  --providers.file.directory=/config >/dev/null

if ! podman exec -i "$app" python3 - <<'PY'
import ssl
from time import sleep
from urllib.request import Request, urlopen

request = Request("https://traefik/", headers={"Host": "ivt-py.backend.example.test"})
context = ssl._create_unverified_context()  # Disposable proxy with its local test certificate.
for attempt in range(20):
    try:
        with urlopen(request, context=context, timeout=2) as response:
            assert response.status == 200
            assert b"Hostname:" in response.read(), "Unexpected IVT response"
            print("Traefik proxied HTTPS to IVT and returned HTTP 200.")
            break
    except OSError:
        if attempt == 19:
            raise
        sleep(0.5)
PY
then
  podman logs --tail 20 "$proxy" >&2
  podman logs --tail 20 "$app" >&2
  exit 1
fi
