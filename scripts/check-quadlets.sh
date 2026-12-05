#!/usr/bin/env bash
set -euo pipefail
shopt -s globstar nullglob

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
generator=/usr/lib/systemd/system-generators/podman-system-generator
output="$(mktemp)"
trap 'rm -f -- "$output"' EXIT

containers=("$repo"/quadlets/**/*.container)
if (( ${#containers[@]} == 0 )); then
  printf 'No container Quadlets found in %s\n' "$repo/quadlets" >&2
  exit 1
fi

for unit in "${containers[@]}"; do
  if ! grep -Eq '^Image=[^[:space:]@]+@sha256:[a-f0-9]{64}$' "$unit"; then
    printf 'Expected a digest-pinned image in %s\n' "$unit" >&2
    exit 1
  fi
done

if ! QUADLET_UNIT_DIRS="$repo/quadlets" "$generator" --dryrun >"$output" 2>&1; then
  cat "$output" >&2
  exit 1
fi

for unit in "$repo"/quadlets/**/*; do
  name="$(basename -- "$unit")"
  case "$name" in
    *.container) service="${name%.container}.service" ;;
    *.network) service="${name%.network}-network.service" ;;
    *.volume) service="${name%.volume}-volume.service" ;;
    *) continue ;;
  esac
  if ! grep -Fq -- "---$service---" "$output"; then
    printf 'Quadlet generator did not produce %s\n' "$service" >&2
    cat "$output" >&2
    exit 1
  fi
done

printf 'Quadlet generation passed for all digest-pinned containers, networks and volumes.\n'
