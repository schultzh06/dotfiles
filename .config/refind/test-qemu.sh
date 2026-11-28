#!/usr/bin/env bash
# Boot this rEFInd config in QEMU + OVMF (headless, no root) and screenshot it.
#   ./test-qemu.sh [outdir] [monitor commands...]
# e.g. ./test-qemu.sh /tmp/rt "sendkey right" "sendkey f2" sleep:1
# The ESP is a plain folder (QEMU fat: drive) laid out like install.sh does;
# rEFInd boots as EFI/BOOT/BOOTX64.EFI (this OVMF has no shell), and
# systemd-boot stands in for the UKIs. Writes main.png (menu after boot) and
# shot.png (after the commands).
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
out="$(realpath -m "${1:-$src/test-out}")"; shift || true
rm -rf "$out"; mkdir -p "$out"
esp=$out/esp
for d in "$esp/EFI/refind" "$esp/EFI/BOOT"; do
    mkdir -p "$d"
    cp -r "$src/theme" "$d/theme"
    sed 's/@WINBOOT@/0000/' "$src/refind.conf" > "$d/refind.conf"
    cp "$src/theme.conf" "$src/fwsetup/fwsetup.efi" "$d/"
done
cp /usr/share/refind/refind_x64.efi "$esp/EFI/BOOT/BOOTX64.EFI"
mkdir -p "$esp/EFI/Linux"
for k in arch-linux arch-linux-lts; do cp /usr/lib/systemd/boot/efi/systemd-bootx64.efi "$esp/EFI/Linux/$k.efi"; done
cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$out/vars.fd"

timeout 120 qemu-system-x86_64 -machine q35 -m 512 -display none -net none \
    -device VGA,xres=1920,yres=1080 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
    -drive if=pflash,format=raw,file="$out/vars.fd" \
    -drive file=fat:rw:"$esp",format=raw,media=disk \
    -monitor unix:"$out/mon.sock",server,nowait &
qemu=$!

python3 -I - "$out" "$@" <<'EOF'
import socket, sys, time
out, cmds = sys.argv[1], sys.argv[2:]
s = socket.socket(socket.AF_UNIX)
for _ in range(100):
    try: s.connect(out + "/mon.sock"); break
    except OSError: time.sleep(0.2)
def send(c): s.sendall((c + "\n").encode()); time.sleep(1.5)
time.sleep(14)
send(f"screendump {out}/main.ppm")
for c in cmds:
    if c.startswith("sleep:"): time.sleep(float(c[6:]))
    else: send(c)
send(f"screendump {out}/shot.ppm")
s.sendall(b"quit\n")
EOF
wait $qemu || true
for f in main shot; do magick "$out/$f.ppm" "$out/$f.png" 2>/dev/null && rm "$out/$f.ppm"; done
echo "screenshots in $out"
