"""Generate Image Builder inputs for the disposable Oracle guest."""

import json
from pathlib import Path


repo = Path(__file__).resolve().parent.parent
units = {
    path.stem: path.read_text()
    for path in (repo / "quadlets").rglob("*.container")
}
selected = {"traefik", "ivt-py", "mongodb", "loki", "mimir"}
masked = (units.keys() - selected) | {"alloy", "crowdsec-firewall-bouncer", "sshd"}
secrets = sorted({
    line.removeprefix("Secret=").split(",", 1)[0]
    for unit in units.values()
    for line in unit.splitlines()
    if line.startswith("Secret=")
})

routes = (repo / "config/traefik/routes.yaml.template").read_text()
routes = routes.replace("${FRONTEND_DOMAIN}", "front.example.test")
routes = routes.replace("${BACKEND_DOMAIN}", "back.example.test")
routes = routes.replace("      tls:\n        certResolver: letsencrypt", "      tls: {}")
if "${" in routes or "certResolver:" in routes:
    raise SystemExit("Test routes still contain placeholders or an ACME resolver.")

traefik_exec = next(line for line in units["traefik"].splitlines() if line.startswith("Exec="))
traefik_exec = traefik_exec.split(" --certificatesresolvers.", 1)[0]

prepare = """set -euo pipefail
install -D -m 0644 /etc/iac-vm/routes.yaml /var/lib/iac/oracle/traefik/routes.yaml
while IFS= read -r name; do
    if ! podman secret exists "$name"; then
        printf 'synthetic-%s' "$name" | podman secret create "$name" - >/dev/null
    fi
done </etc/iac-vm/secret-names
"""

files = {
    "/etc/iac-vm/routes.yaml": routes,
    "/etc/iac-vm/secret-names": "\n".join(secrets) + "\n",
    "/etc/iac-vm/prepare.sh": prepare,
    "/etc/iac-vm/checkout.sh": (repo / "scripts/check-vm-workloads.sh").read_text(),
    "/etc/containers/systemd/traefik.container.d/90-vm-test.conf": (
        f"[Container]\nExec=\n{traefik_exec}\n"
    ),
    "/etc/systemd/system/iac-oracle-prepare.service.d/90-vm-test.conf": (
        "[Service]\n"
        "ExecStartPre=/usr/bin/bash /etc/iac-vm/prepare.sh\n"
        "ExecStartPost=/usr/bin/systemd-run --no-block --unit=iac-vm-checkout "
        "--property=After=oracle-workloads.target /usr/bin/bash /etc/iac-vm/checkout.sh\n"
    ),
}
kernel_args = ["console=ttyS0,115200n8"]
kernel_args.extend(f"systemd.mask={name}.service" for name in sorted(masked))
print(json.dumps({"customizations": {
    "kernel": {"append": " ".join(kernel_args)},
    "directories": [
        {"path": str(directory), "ensure_parents": True}
        for directory in sorted({Path(path).parent for path in files})
    ],
    "files": [{"path": path, "data": data} for path, data in files.items()],
}}, indent=2))
