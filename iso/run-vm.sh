#!/usr/bin/env bash
# Abre a ISO do Orbe numa máquina virtual (QEMU + KVM, UEFI, vídeo com aceleração).
#   iso/run-vm.sh [arquivo.iso]     (padrão: a ISO mais nova em ~/.cache/orbe-iso/out)
# Com um disco virtual de 40 GB (~/.cache/orbe-iso/disco.qcow2) para testar a instalação.
set -euo pipefail
W="${ORBE_ISO_DIR:-$HOME/.cache/orbe-iso}"
ISO="${1:-$(ls -t "$W"/out/*.iso 2>/dev/null | head -1)}"
[ -f "$ISO" ] || { echo "Nenhuma ISO. Rode iso/build.sh antes."; exit 1; }
DISK="$W/disco.qcow2"
[ -f "$DISK" ] || qemu-img create -f qcow2 "$DISK" 40G >/dev/null
VARS="$W/ovmf-vars.fd"
[ -f "$VARS" ] || cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$VARS"
exec qemu-system-x86_64 \
    -name "Orbe (máquina virtual)" \
    -enable-kvm -machine q35 -cpu host -smp 4 -m 6G \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
    -drive if=pflash,format=raw,file="$VARS" \
    -drive file="$DISK",if=virtio,format=qcow2 \
    -cdrom "$ISO" -boot order=d,menu=on \
    -device virtio-vga-gl,xres=1600,yres=900 -display gtk,gl=on,zoom-to-fit=on \
    -device virtio-net-pci,netdev=n0 -netdev user,id=n0 \
    -device intel-hda -device hda-duplex \
    -device qemu-xhci -device usb-tablet \
    -monitor unix:"$W/monitor.sock",server,nowait
