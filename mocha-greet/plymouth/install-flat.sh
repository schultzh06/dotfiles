#!/usr/bin/env bash
# Install the catppuccin-mocha-flat Plymouth theme (rEFInd background + the
# quickshell-flat lock screen's password field), make it the default, and
# rebuild the UKIs (Plymouth lives in the initramfs).
# Run with: sudo bash ~/mocha-greet/plymouth/install-flat.sh
# The accent is baked in at install time: re-run after `wf-profile accent`.
# Roll back: sudo plymouth-set-default-theme catppuccin-mocha-arch && sudo mkinitcpio -P
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
here="$(cd "$(dirname "$0")" && pwd)"
user=${SUDO_USER:-schultzh}
name=catppuccin-mocha-flat
dest=/usr/share/plymouth/themes/$name

# Assets are rendered as the user (writes into ~/mocha-greet, reads their accent)
sudo -u "$user" python3 "$here/gen-flat.py"

# LUKS root partition name for the prompt, from rd.luks.name=<uuid>=root
uuid=$(sed -n 's/.*rd\.luks\.name=\([0-9a-fA-F-]*\)=.*/\1/p' /proc/cmdline)
rootdev=$(basename "$(readlink -f "/dev/disk/by-uuid/$uuid")" 2>/dev/null || true)
[ -n "$uuid" ] && [ -n "$rootdev" ] && [ "$rootdev" != "$uuid" ] || rootdev=root

install -d "$dest"
install -m644 "$here/$name"/*.png "$here/$name/$name.plymouth" "$dest/"
sed "s/@ROOTDEV@/$rootdev/" "$here/$name/$name.script" > "$dest/$name.script"
chmod 644 "$dest/$name.script"

plymouth-set-default-theme "$name"
mkinitcpio -P
echo "Plymouth theme $name installed (prompt device: $rootdev)."
