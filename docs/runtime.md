# Oracle workload runtime

The Oracle bootc image installs Quadlets in `/usr/share/containers/systemd/` and enables `oracle-workloads.target`. The workload services start after `iac-oracle-prepare.service` succeeds. See the [runtime diagram](diagrams/runtime.drawio) for the earlier design draft and [workload ownership](decisions/0002-workloads-and-ingress.md) for the accepted scope.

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

## Network and state

- `edge` connects Traefik and routed frontends. Rootful Traefik binds TCP 80, 443 and 8443. The Oracle firewall zone opens those ports and SSH. Its metrics port binds to loopback. The file provider avoids mounting a container engine socket.
- `database` connects MongoDB to its consumers. MongoDB also publishes its administrative port on host loopback in the legacy definition, but the scaffold uses only the database network. Applications address it as `mongodb:27017`.
- `telemetry` connects Grafana, Loki, Mimir and CrowdSec. Loki, Mimir and CrowdSec's LAPI and metrics host ports bind to loopback. Any cross-host telemetry ingress still needs an authenticated route. Alloy and the firewall bouncer are host services owned by the base, with Oracle-specific endpoints to be supplied by the role.
- Named volumes retain MongoDB, monitoring, CrowdSec and Traefik certificate state. A bootc rollback does not restore those volumes.

## Inputs before activation

The future Oracle bootstrap must materialize the `Secret=` names from Oracle Vault in the rootful Podman store. Names and target variables are declared directly in their consuming Quadlets. MongoDB's root credentials are initialization inputs and do not rotate an existing database account on their own. The application DSNs need appropriately scoped database users.

The checked-in `config/` contains existing single-node Loki/Mimir settings, CrowdSec acquisition, Grafana data sources and the Traefik route template. At deployment, render the validated `FRONTEND_DOMAIN` and `BACKEND_DOMAIN` values into `/var/lib/iac/oracle/traefik/routes.yaml`. The preparation unit checks for rendered routes and all referenced rootful secrets, then installs the packaged monitoring defaults under `/var/lib/iac/oracle/`. Once the prerequisites are present, start `oracle-workloads.target` or reboot. Production route/TLS behavior, booted firewall behavior, Grafana dashboards and alerting, CrowdSec collections and authentication, registry access, and automatic Vault retrieval still need integration and a disposable VM test. Production rollout uses the host's scheduled pull and remains outside this scaffold.
