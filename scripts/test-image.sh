#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

usage() {
  cat <<'EOF'
Usage: test-image.sh --base ROOTFUL_BOOTC_IMAGE
       test-image.sh --image ROOTFUL_ORACLE_IMAGE
       test-image.sh --disk FIXTURE_QCOW2

Build the Oracle image with --base, convert a built image with --image, or
boot a previously generated test disk with --disk. Disk builds use sudo.
EOF
}

if [[ ${1:-} == --help ]]; then
  usage
  exit 0
fi
if [[ $# != 2 || ! $1 =~ ^--(base|image|disk)$ || -z $2 || $2 == -* ]]; then
  usage >&2
  exit 2
fi

command -v qemu-system-x86_64 qemu-img >/dev/null
firmware=${IAC_VM_FIRMWARE:-/usr/share/OVMF/OVMF_CODE.fd}
firmware_vars=${IAC_VM_FIRMWARE_VARS:-/usr/share/OVMF/OVMF_VARS.fd}
if [[ ! -r "$firmware" || ! -r "$firmware_vars" ]]; then
  printf 'Cannot read the UEFI firmware pair. Set IAC_VM_FIRMWARE and IAC_VM_FIRMWARE_VARS.\n' >&2
  exit 1
fi

run_dir=$(mktemp -d "${IAC_VM_TMPDIR:-/var/tmp}/iac-oracle-vm.XXXXXX")
serial_log="$run_dir/serial.log"
overlay="$run_dir/session.qcow2"
vm_pid=
cleanup_oracle_vm() {
  if [[ -n "$vm_pid" ]]; then
    kill "$vm_pid" 2>/dev/null || true
    wait "$vm_pid" 2>/dev/null || true
  fi
  rm -f -- "$overlay" "$run_dir/uefi-vars.fd"
}
trap cleanup_oracle_vm EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
printf 'Test artifacts are in %s\n' "$run_dir"

if [[ $1 == --disk ]]; then
  disk=$(realpath -e -- "$2")
else
  oracle_image=$2
  if [[ $1 == --base ]]; then
    oracle_image="localhost/iac-oracle:$(basename -- "$run_dir" | tr '.' '-')"
    sudo podman build --pull=never --format oci --build-arg "BOOTC_BASE=$2" \
      --tag "$oracle_image" "$repo"
  fi
  sudo podman image inspect --format 'Testing Oracle image {{.Id}} ({{.Architecture}})' "$oracle_image"
  python3 "$repo/scripts/build-vm-fixtures.py" > "$run_dir/blueprint.json"
  printf 'Building the test disk. See %s for progress.\n' "$run_dir/image-builder.log"
  image_builder=(sudo image-builder)
  if [[ -n ${IAC_VM_IMAGE_BUILDER_IMAGE:-} ]]; then
    podman_storage=$(sudo podman info --format '{{.Store.GraphRoot}}')
    image_builder=(sudo podman run --rm --privileged
      --volume "$podman_storage:/var/lib/containers/storage"
      --volume "$run_dir:$run_dir" "$IAC_VM_IMAGE_BUILDER_IMAGE")
  fi
  if ! "${image_builder[@]}" build --bootc-ref "$oracle_image" --bootc-default-fs ext4 \
    --blueprint "$run_dir/blueprint.json" --output-dir "$run_dir" --output-name oracle-test qcow2 \
    > "$run_dir/image-builder.log" 2>&1; then
    tail -40 "$run_dir/image-builder.log" >&2
    exit 1
  fi
  disk=$(find "$run_dir" -maxdepth 1 -type f -name '*.qcow2' -print -quit)
  if [[ -z "$disk" ]]; then
    printf 'Image Builder did not produce a QCOW2 in %s.\n' "$run_dir" >&2
    exit 1
  fi
  printf 'Reuse this test disk with --disk %s\n' "$disk"
fi

qemu-img create -q -f qcow2 -F qcow2 -b "$disk" "$overlay"
install -m 0600 "$firmware_vars" "$run_dir/uefi-vars.fd"
printf 'Booting under QEMU. Guest console is in %s\n' "$serial_log"
qemu-system-x86_64 -machine q35 -accel tcg -cpu max -smp 4 -m 4096 \
  -drive "if=pflash,unit=0,format=raw,readonly=on,file=$firmware" \
  -drive "if=pflash,unit=1,format=raw,file=$run_dir/uefi-vars.fd" \
  -drive "file=$overlay,format=qcow2,if=virtio" \
  -display none -monitor none -serial "file:$serial_log" \
  -nic user,model=virtio-net-pci -no-reboot &
vm_pid=$!

SECONDS=0
while (( SECONDS < 600 )); do
  if [[ -f "$serial_log" ]]; then
    if grep -aEq '^IAC_VM_CHECKOUT_PASSED[[:space:]]*$' "$serial_log"; then
      grep -aE '^oracle-(traefik|ivt-py|mongodb|loki|mimir) .*Up' "$serial_log" || true
      printf 'Guest checkout passed after %s seconds.\n' "$SECONDS"
      exit 0
    fi
    if grep -aEq '^IAC_VM_CHECKOUT_FAILED[[:space:]]*$' "$serial_log"; then
      break
    fi
  fi
  if ! kill -0 "$vm_pid" 2>/dev/null; then
    break
  fi
  sleep 1
done

printf 'Guest checkout did not pass. See %s.\n' "$serial_log" >&2
if [[ -f "$serial_log" ]]; then
  tail -40 "$serial_log" | cut -c1-280 >&2
fi
exit 1
