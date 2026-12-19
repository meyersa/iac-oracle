# 0001. Runtime inputs and validation

Accepted on 2026-12-04. The runtime input contract and release coverage are still in implementation. The workspace originally recorded this decision as `iac-workspace/docs/decisions/0010-oracle-runtime-validation.md`.

## Inputs and startup

- Use explicit local and production modes. Production gets credentials from Oracle Vault. The intended retrieval path uses OCI CLI instance-principal authentication scoped to the required secret IDs. A fetch failure or missing required production input blocks activation.
- Materialize Podman secrets and host agent configuration before the consumers start. Alloy and CrowdSec's firewall bouncer are required on Oracle. Local validation reports services outside the selected suite as skipped.
- Keep Traefik's static resolver and dynamic routes consistent. Production ACME mode requires a TLS contact email. Local mode uses a local certificate and emits TLS routes without an ACME resolver. Keep deployment domains and the contact address outside version control.

## Validation

- Boot the built Oracle image and exercise its packaged systemd, Podman, preparation unit, and Quadlets. A build and successful Quadlet generation are preliminary checks.
- Start with Traefik, IVT, MongoDB, Loki, and Mimir. Require healthy status when a Podman health check exists. Otherwise verify stable running without exits or restarts during the observation window. Use available readiness probes and send a separate HTTPS request through Traefik to IVT.
- Use synthetic per-instance inputs and disposable state. Extend coverage as applications acquire health checks, development modes, or fixture dependencies. Report missing requirements as blocked. Use a separately selected integration run for live APIs, DNS, and ACME. A secondary domain can be supplied for that run.
- Use guest logs and the journal for local diagnosis. CI and production use the role's scripted checkout. The [local VM checkout](../validation.md) covers the initial five workloads. CI and production integration of the checkout remains pending.
- Release validation additionally covers boot on the production architecture, SELinux, host networking, upgrade, and rollback.

## Observed local evidence

The Fedora WSL trial used QEMU software emulation with an amd64 Oracle image, `sha256:5d5943832d1aa35a757e03f34e32cc33bd5055787d503a63cefda28c0ac82c8c`. Its sources were `iac-oracle/Containerfile` at clean revision `09b8689` and `iac-bootc/Containerfile` at clean revision `2da3a90`, with the Fedora 46 digest substituted in a temporary build file because the pinned digest was unavailable. The trial records were logged on the WSL host on 2026-12-19. A guest without fixtures reached multi-user and correctly blocked Oracle workload startup. A guest with synthetic inputs passed the five-workload checkout. The subsequent run of `iac-oracle/scripts/test-image.sh` from the dirty `09b8689` checkout passed in 313 seconds. GitHub Actions and production remain unverified.

Earlier nested Podman experiments established a bridge using scoped namespace capabilities, TUN access, disposable subordinate ID mappings, VFS storage, and writable network sysctls. Nested registry DNS and the full workload run remained unverified on that path. The VM procedure exercises the packaged environment with fewer host-specific adjustments. Loki and Mimir's pinned images lack an in-image shell and use their HTTP readiness endpoints for this test.
