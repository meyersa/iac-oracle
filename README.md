# Oracle workloads

This repository defines the rootful Podman workloads for the Oracle app server. The derived bootc image installs the Quadlets under `/usr/share/containers/systemd/` and enables `oracle-workloads.target` at boot. The target starts the Quadlet services after the Oracle preparation unit succeeds.

The editable [Oracle runtime diagram](docs/diagrams/runtime.drawio) is an earlier design draft. The Quadlet files describe the current scaffold.

## Workload layout

| Quadlet directory | Contents |
| --- | --- |
| `ingress/` | Traefik and its certificate volume |
| `applications/` | Applications, with dedicated folders for CloudsCT and TruthRadar |
| `data/` | MongoDB and its data volume |
| `observability/` | Grafana, Loki, Mimir, and their volumes |
| `security/` | CrowdSec and its volumes |
| `support/` | GeoIP API |
| `networks/` | Shared edge, database, and telemetry networks |

Preserve the directory tree when installing under `/usr/share/containers/systemd/`. Podman reads it recursively. Keep Quadlet filenames unique across the tree because systemd service names and cross-workload references use those basenames.

## Build and validate locally on Fedora

Build from the existing local development base. Supply an approved `iac-bootc@sha256:…` image reference for a release build.

```sh
podman build --pull=never --format oci \
  --build-arg BOOTC_BASE=localhost/iac-bootc:fedora46-agents \
  --tag localhost/iac-oracle:dev .
```

```sh
./scripts/check-quadlets.sh
podman run --rm --network=none --entrypoint bash \
  --volume "$PWD/scripts:/checks:ro" \
  localhost/iac-oracle:dev /checks/check-runtime.sh
./scripts/check-proxy.sh
./scripts/check-telemetry.sh
```

The Quadlet and runtime checks validate image pins, generated startup units, host tools and the offline firewall configuration. The proxy check pulls the pinned Traefik and IVT images, starts them on an isolated network, and verifies an HTTPS request reaches IVT. It uses dummy DNS names and Traefik's local TLS certificate, with ACME disabled and no published host ports. The telemetry check runs the pinned Loki and Mimir images with disposable storage and checks both readiness endpoints. Grafana dashboards, alerting and external endpoint checks can be tested separately once their inputs are defined.

## Runtime validation contract

Oracle production requires every declared workload and both host agents, Alloy and the CrowdSec firewall bouncer. A service is optional only when explicitly deferred for this role. Missing required credentials or endpoints must block production activation. Other host roles can choose their own policy.

Run local validation with synthetic, per-instance inputs and disposable storage. Start with Traefik, IVT, MongoDB, Loki and Mimir. Require `healthy` in `podman ps` when a health check exists. For containers without a health check, verify they stay running without exits or restarts during the observation window. Report running state separately and run any available readiness probes. Test the Traefik-to-IVT response separately to verify routing. Apps can supply dev modes or fixture dependencies as they join the suite. Keep calls to live APIs and secondary-domain DNS or ACME validation in an explicit integration run.

Use logs and the systemd journal for local diagnosis. CI/CD and production validation use a scripted checkout. The shared checkout entry point is pending.

The disposable systemd container test currently reaches the Oracle preparation unit. The full workload target still requires the local bundle and TLS mode to be implemented and exercised. Container validation precedes a disposable VM test of boot, firewall and recovery.

## Network and state

- `edge` connects Traefik and routed frontends. Rootful Traefik binds TCP 80, 443 and 8443. The Oracle firewall zone opens those ports and SSH. Its metrics port binds to loopback. The file provider avoids mounting a container engine socket.
- `database` connects MongoDB to its consumers. MongoDB also publishes its administrative port on host loopback in the legacy definition, but the scaffold uses only the database network. Applications address it as `mongodb:27017`.
- `telemetry` connects Grafana, Loki, Mimir and CrowdSec. Loki, Mimir and CrowdSec's LAPI and metrics host ports bind to loopback. Any cross-host telemetry ingress still needs an authenticated route. Alloy and the firewall bouncer are host services owned by the base, with Oracle-specific endpoints to be supplied by the role.
- Named volumes retain MongoDB, monitoring, CrowdSec and Traefik certificate state. A bootc rollback does not restore those volumes.

## Inputs before activation

The future Oracle bootstrap must materialize the `Secret=` names from Oracle Vault in the rootful Podman store. Names and target variables are declared directly in their consuming Quadlets. MongoDB's root credentials are initialization inputs and do not rotate an existing database account on their own. The application DSNs need appropriately scoped database users.

The checked-in `config/` contains existing single-node Loki/Mimir settings, CrowdSec acquisition, Grafana data sources and the Traefik route template. At deployment, render the validated `FRONTEND_DOMAIN` and `BACKEND_DOMAIN` values into `/var/lib/iac/oracle/traefik/routes.yaml`. The preparation unit checks for rendered routes and all referenced rootful secrets, then installs the packaged monitoring defaults under `/var/lib/iac/oracle/`. Once the prerequisites are present, start `oracle-workloads.target` or reboot. Production route/TLS behavior, booted firewall behavior, Grafana dashboards and alerting, CrowdSec collections and authentication, registry access, and automatic Vault retrieval still need integration and a disposable VM test. Production rollout uses the host's scheduled pull and remains outside this scaffold.
