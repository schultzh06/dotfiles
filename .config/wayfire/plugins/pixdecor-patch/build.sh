#!/bin/sh
# Builds pixdecor (soreau/pixdecor, as bundled by wayfire-plugins-extra) with
# the local patches in this folder. Clone + build live in ~/.cache (no nested
# git repo in the dotfiles tree). Prints the built .so path; install it as
# ~/.local/lib/wayfire/libpixdecor-patched-rN.so (bump N for every hot-load).
set -eu
REV=${REV:-d74909d}   # pixdecor HEAD when wayfire-plugins-extra 0.11.2 was built
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${XDG_CACHE_HOME:-$HOME/.cache}/pixdecor-patch/src
if [ ! -d "$SRC/.git" ]; then
    git clone -q https://github.com/soreau/pixdecor.git "$SRC"
fi
cd "$SRC"
git fetch -q origin
git checkout -q -f "$REV"
git clean -qfdx
for p in "$HERE"/*.patch; do git apply "$p"; done
# exports.map + -fno-gnu-unique: keep every symbol local, so this copy never
# binds to the stock libpixdecor.so's code (see exports.map).
rm -rf build
meson setup build \
    -Dcpp_args=-fno-gnu-unique \
    -Dcpp_link_args="-Wl,--version-script=$HERE/exports.map" >/dev/null
ninja -C build >&2
nm -D --defined-only build/src/libpixdecor.so | grep -c ' T ' | xargs -I{} echo "exported functions: {} (expect 2)" >&2
ls "$SRC"/build/src/libpixdecor.so 2>/dev/null || ls "$SRC"/build/libpixdecor.so
