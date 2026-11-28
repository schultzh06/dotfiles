#!/usr/bin/env bash
# Install mocha-greet and make it greetd's greeter (ReGreet stays installed as a fallback).
# Run with: sudo bash ~/mocha-greet/install.sh   (safe to re-run after tweaks)
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
ts=$(date +%Y%m%d-%H%M%S)

install -m755 "$src/greeter.py" /usr/local/bin/mocha-greet
install -d /usr/local/share/mocha-greet
cp -rT "$src/data" /usr/local/share/mocha-greet
chmod -R u=rwX,go=rX /usr/local/share/mocha-greet

# Last user/session memory, writable by the greeter user only
install -d -o greeter -g greeter -m750 /var/lib/mocha-greet

# 2x so it's sized like Wayfire at 1.6 (cage itself starts at 1x).
# cage ignores XCURSOR_THEME and always loads the "default" cursor theme (Adwaita
# system-wide), so XCURSOR_PATH puts our own "default" -> Bibata-Modern-Ice first.
cmd='command = "env XCURSOR_PATH=/usr/local/share/mocha-greet/cursors:/usr/share/icons XCURSOR_THEME=Bibata-Modern-Ice XCURSOR_SIZE=24 cage -s -m last -- env GDK_SCALE=2 /usr/local/bin/mocha-greet"'
if ! grep -qxF "$cmd" /etc/greetd/config.toml; then
    cp -a /etc/greetd/config.toml "/etc/greetd/config.toml.bak-$ts"
    sed -i "s|^command = .*|$cmd|" /etc/greetd/config.toml
    echo "greetd config updated (backup: config.toml.bak-$ts)"
fi
grep '^command' /etc/greetd/config.toml
