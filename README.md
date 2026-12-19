# Oracle workloads

This repository builds the Oracle app-server image from `iac-bootc`. It owns the Podman Quadlets, workload configuration, and Oracle runtime inputs.

## Quickstart

On x86-64 Fedora or Fedora WSL, install Podman, Image Builder, QEMU, and OVMF. Then use an Oracle image already in rootful Podman storage.

```bash
./scripts/test-image.sh --image localhost/iac-oracle:dev
```

Use `--base` to build this checkout from an existing rootful base image. Use `--disk` with the QCOW2 path printed by a previous run to repeat the test. The guest runs the five-workload checkout with synthetic inputs.

- [Build and validation procedures](docs/validation.md)
- [Workload layout, networking, and deployment inputs](docs/runtime.md)
- [Oracle runtime decisions](docs/decisions/0001-runtime-inputs-and-validation.md)
- [Oracle runtime diagram](docs/diagrams/runtime.drawio)
