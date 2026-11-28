#!/bin/bash
# Install/refresh rEFInd on the ESP with the Mocha theme. Run: sudo ./install.sh
# (fwsetup.efi must be built first: make -C ~/.config/refind/fwsetup)
# Safe to re-run (after editing refind.conf, or after a `refind` package update).
# systemd-boot is left installed as the fallback boot entry.
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
SRC=$(dirname "$(readlink -f "$0")")
ESP=/efi
DEST=$ESP/EFI/refind

pacman -S --needed --noconfirm refind sbctl efibootmgr

[ -f "$ESP/EFI/Linux/arch-linux.efi" ] || { echo "no $ESP/EFI/Linux/arch-linux.efi; fix the Arch entry in refind.conf" >&2; exit 1; }

winboot=$(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\{0,1\} Windows Boot Manager.*/\1/p' | head -n1)
[ -n "$winboot" ] || { echo "no 'Windows Boot Manager' EFI entry" >&2; exit 1; }

# Files on the ESP
install -d "$DEST"
install -m644 /usr/share/refind/refind_x64.efi "$DEST/refind_x64.efi"
[ -f "$SRC/fwsetup/fwsetup.efi" ] || { echo "build it first: make -C $SRC/fwsetup" >&2; exit 1; }
install -m644 "$SRC/fwsetup/fwsetup.efi" "$DEST/fwsetup.efi"
rm -rf "$DEST/theme"
cp -r "$SRC/theme" "$DEST/theme"
sed "s/@WINBOOT@/$winboot/" "$SRC/refind.conf" > "$DEST/refind.conf"
install -m644 "$SRC/theme.conf" "$DEST/theme.conf"

# Secure Boot: sign with the sbctl keys (-s saves it in sbctl's list so
# `sbctl sign-all` / its pacman hook keep it signed).
sbctl sign -s "$DEST/refind_x64.efi"
sbctl sign -s "$DEST/fwsetup.efi"

# Older installs followed the desktop accent through a sudo helper; the accent
# is fixed (lavender) now, so remove those leftovers.
rm -f /usr/local/bin/refind-accent /etc/sudoers.d/refind-accent "$DEST/accent.conf"

# Firmware boot entry, first in BootOrder (systemd-boot stays right after it)
if ! efibootmgr | grep -q '^Boot[0-9A-Fa-f]\{4\}\*\{0,1\} rEFInd'; then
    part=$(findmnt -no SOURCE "$ESP")              # e.g. /dev/nvme0n1p1
    disk=/dev/$(lsblk -no PKNAME "$part")
    partnum=$(cat "/sys/class/block/$(basename "$part")/partition")
    efibootmgr --quiet --create --disk "$disk" --part "$partnum" \
        --loader '\EFI\refind\refind_x64.efi' --label rEFInd
fi
refind=$(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\{0,1\} rEFInd.*/\1/p' | head -n1)
rest=$(efibootmgr | sed -n 's/^BootOrder: //p' | tr ',' '\n' | grep -vix "$refind" | paste -sd,)
efibootmgr --quiet --bootorder "$refind${rest:+,$rest}"

echo "rEFInd installed (Windows = Boot$winboot)."
efibootmgr | sed -n '/^BootOrder/p;/^Boot[0-9A-F]\{4\}/p'
