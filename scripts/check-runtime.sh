#!/usr/bin/env bash
set -euo pipefail

shopt -s globstar
[[ "$(systemctl is-enabled oracle-workloads.target)" == enabled ]]
[[ "$(firewall-offline-cmd --get-default-zone)" == iac-oracle ]]
for service in ssh http https; do
  firewall-offline-cmd --zone=iac-oracle --query-service="$service"
done
[[ "$(firewall-offline-cmd --zone=iac-oracle --list-ports)" == 8443/tcp ]]
firewall-offline-cmd --check-config
command -v alloy crowdsec-firewall-bouncer oci >/dev/null

output="$(mktemp -d)"
trap 'rm -rf -- "$output"' EXIT
mkdir "$output"/{normal,early,late}
/usr/lib/systemd/system-generators/podman-system-generator "$output/normal" "$output/early" "$output/late"

for unit in /usr/share/containers/systemd/**/*.container; do
  name="$(basename "$unit" .container)"
  service="$output/normal/$name.service"
  test -L "$output/normal/oracle-workloads.target.wants/$name.service"
  grep -Fxq 'Requires=iac-oracle-prepare.service' "$service"
done

printf 'Oracle firewall, host tools, and workload boot wiring passed.\n'
