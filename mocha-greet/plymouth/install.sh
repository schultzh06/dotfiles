#!/usr/bin/env bash
# Install the catppuccin-mocha-arch Plymouth theme and rebuild the UKIs (Plymouth
# lives in the initramfs, so theme changes need mkinitcpio).
# Run with: sudo bash ~/mocha-greet/plymouth/install.sh
#
# Layout: logo (160px) + 48px gap + prompt/spinner (34px), centred as a group on the
# 1600px-tall panel. Plymouth runs this panel at 1x (210 dpi / 135 < 1.625), and the
# two-step plugin places things as:
#   watermark top = a * (H - 160)   dialog top = a * (H - 34)   spinner centre = a * H
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)/catppuccin-mocha-arch"

install -d /usr/share/plymouth/themes/catppuccin-mocha-arch
install -m644 "$src"/* /usr/share/plymouth/themes/catppuccin-mocha-arch/
mkinitcpio -P
