# 0002. Workload scope and ingress

Accepted on 2026-12-04. The workspace's decision `docs/decisions/0009-oracle-workload-ownership.md` records the shared base and derived role boundary.

- Package the Oracle Quadlets in the derived image. Group files by workload and start them through systemd after runtime inputs are prepared. Podman networks are named `edge`, `database`, and `telemetry`.
- Add Traefik ingress on TCP 80, 443, and 8443. Keep telemetry and administration listeners on loopback where configured for local access.
- Require all declared Oracle workloads and both host agents in production unless explicitly deferred for this role. The CrowdSec server is an Oracle workload. Its firewall bouncer and Alloy are supplied by the shared base.
- Use GeoIP in place of the standalone MaxMind API. GeoIP still requires MaxMind inputs.
- Defer Cloudflared until a workload requires a tunnel. Legacy evidence and uncertainty about tunnel consumers are recorded in `iac-workspace/docs/inventory/oracle-quadlet-evidence.md`.
- Grafana dashboards and alerting, actual remote telemetry consumers, and dynamic DNS requirements remain open. The [runtime diagram](../diagrams/runtime.drawio) preserves earlier design context.
