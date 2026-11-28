#!/usr/bin/env bash
# Run the catppuccin-mocha-flat theme headless (no root, nothing on screen)
# and save screenshots: spinner frames, the PIN prompt, typed dots + message.
#   ./test-headless.sh [outdir]      (default: ./test-out)
# How: an unprivileged user+mount namespace swaps in the theme, a plymouthd
# config and the Inter font as Plymouth.ttf (what the initramfs has), hides
# label-pango.so so the initramfs's freetype label plugin is used, then runs
# plymouthd's X11 renderer inside a headless cage (Xwayland) and grabs it with
# grim. Keystrokes go to that private compositor only. Sizes: 1280x720 window.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
name=catppuccin-mocha-flat

if [ "${1:-}" != "--inner" ]; then
    out="$(realpath -m "${1:-$here/test-out}")"
    rm -rf "$out"; mkdir -p "$out/theme" "$out/etc"
    cp "$here/$name"/* "$out/theme/"
    sed -i 's/@ROOTDEV@/nvme0n1p2/' "$out/theme/$name.script"
    printf '[Daemon]\nTheme=%s\nShowDelay=0\n' "$name" > "$out/etc/plymouthd.conf"
    exec timeout 60 unshare -rm "$0" --inner "$out" "$(id -u)"
fi

out=$2 uid=$3
mount -t tmpfs none /usr/share/plymouth/themes
mkdir /usr/share/plymouth/themes/$name && cp "$out"/theme/* /usr/share/plymouth/themes/$name/
mount --bind "$out/etc" /etc/plymouth
font=$(/usr/lib/plymouth/plymouth-font-file "$(sed -n 's/^ *Font *= *//p' "$out/theme/$name.plymouth")")
cp "$font" "$out/Plymouth.ttf"
mount -t tmpfs none /usr/share/fonts && cp "$out/Plymouth.ttf" /usr/share/fonts/
mount --bind /dev/null /usr/lib/plymouth/label-pango.so
mount -t tmpfs none "/run/user/$uid"
mount -t tmpfs none /tmp/.X11-unix
export XDG_RUNTIME_DIR=/run/user/$uid
# Private caches: the tmpfs /usr/share/fonts above must never be written into
# the real ~/.cache/fontconfig (a cache listing only Plymouth.ttf crashes every
# Chromium/Electron app outside with Skia "SkFontMgr_FontConfigInterface: Not implemented").
export XDG_CACHE_HOME="$out/cache"; mkdir -p "$XDG_CACHE_HOME"
unset WAYLAND_DISPLAY DISPLAY

WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
    cage -- sh -c "plymouthd --no-daemon --debug --pid-file=$out/pid > $out/plymouthd.log 2>&1" \
    > "$out/cage.log" 2>&1 &
sleep 4
export WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -m1 '^wayland-[0-9]*$')

plymouth show-splash; sleep 1.2
grim "$out/boot.png"
for k in 1 2 3 4 5 6 7 8; do grim -g "620,468 40x40" "$out/spin-$k.png"; sleep 0.13; done
plymouth ask-for-password --prompt="Please enter security token PIN:" > /dev/null 2>&1 &
sleep 2
grim "$out/prompt.png"
wtype 123456; sleep 1
plymouth display-message --text="Please confirm presence on security token to unlock."; sleep 1
grim "$out/typed.png"
plymouth quit; sleep 1
echo "screenshots in $out"
