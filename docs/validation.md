# Oracle image validation

Use these procedures from the `iac-oracle` checkout. See the [runtime inputs and validation decision](decisions/0001-runtime-inputs-and-validation.md) for required coverage and evidence.

## Container checks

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

## Boot the Oracle image in a disposable VM

On x86-64 Fedora or Fedora WSL, install `image-builder`, `qemu-system-x86-core`, `qemu-img`, and `edk2-ovmf`. The script uses `sudo` for Image Builder and needs an image in rootful Podman storage. QEMU runs as your user with software emulation.

```bash
# Build the Oracle checkout from a base already in rootful Podman storage.
./scripts/test-image.sh --base localhost/iac-bootc:dev

# Or use a previously built Oracle image in the same store.
./scripts/test-image.sh --image localhost/iac-oracle:dev

# To repeat the test, use the QCOW2 path printed by either command.
./scripts/test-image.sh --disk /path/to/oracle-test.qcow2
```

The guest uses the image's systemd, preparation service, Podman and Quadlets. The test disk adds synthetic secrets and local TLS routes with ACME disabled. It starts Traefik, IVT, MongoDB, Loki and Mimir. The checkout checks MongoDB health, Loki and Mimir readiness, and an HTTPS request through Traefik to IVT. The guest pulls pinned images through QEMU's user-mode network. The launcher publishes no guest ports.

Each run uses a fresh writable disk layer and a private copy of the OVMF variable store. To use another firmware package, set `IAC_VM_FIRMWARE` and `IAC_VM_FIRMWARE_VARS` to its matching code and variable files. The launcher shuts down the VM and discards the writable layer and variable store on exit. It retains the generated disk and logs and prints where to find them. The initial Fedora WSL experiment took about five minutes from QEMU launch through checkout. Build a fresh disk after changing the image or test fixtures.

## GitHub Actions

[The image workflow](../.github/workflows/image.yml) opts in to `iac-ci/.github/workflows/reusable-build-image.yml` with a digest-pinned GHCR base. Pull requests build without publishing. On `main`, the shared workflow publishes a multi-architecture candidate. A separate amd64 job pulls the exact published digest and uses the pinned Image Builder container and QEMU software emulation to run the five-workload checkout. A VM failure leaves the candidate available for diagnosis. Production promotion, native arm64 boot coverage, and production bootstrap are separate work.

## Runtime validation contract

Oracle production requires every declared workload and both host agents, Alloy and the CrowdSec firewall bouncer. A service is optional only when explicitly deferred for this role. Missing required credentials or endpoints must block production activation. Other host roles can choose their own policy.

Run local validation with synthetic, per-instance inputs and disposable storage. Start with Traefik, IVT, MongoDB, Loki and Mimir. Require `healthy` in `podman ps` when a health check exists. For containers without a health check, verify they stay running without exits or restarts during the observation window. Report running state separately and run any available readiness probes. Test the Traefik-to-IVT response separately to verify routing. Apps can supply dev modes or fixture dependencies as they join the suite. Keep calls to live APIs and secondary-domain DNS or ACME validation in an explicit integration run.

Use logs and the systemd journal for local diagnosis. CI/CD and production validation use a scripted checkout. The shared checkout entry point is pending.

The disposable VM without fixtures reached Fedora's multi-user target and correctly blocked Oracle workload startup. The VM with synthetic inputs passed the initial five-workload checkout. The production input path, booted firewall enforcement, and recovery still need separate validation.

