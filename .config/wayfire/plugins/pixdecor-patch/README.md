# pixdecor-patch

Local patches for pixdecor (the decorator bundled with
wayfire-plugins-extra; source: github.com/soreau/pixdecor, pinned to the
commit the Arch package was built from, `REV` in `build.sh`).

- `01-no-paint-under-client.patch`: pixdecor paints its titlebar color over its
  whole *input* region, which is padded by the resize-handle size and so
  reaches under the client surface. Behind a translucent window (kitty) that
  showed as a band below the titlebar (5px + a deeper block under the
  buttons when maximized, 1px when floating). The patch subtracts the client
  rect from the paint region; input is unchanged.
- `02-focus-fade.patch`: the titlebar color fades between `bg_color` and
  `fg_color` on focus changes, over `[round-corners] fade_duration` (so it
  matches the outline; 150ms if round-corners isn't loaded). Adds
  `src/fade.hpp`, a copy of `round-corners/fade.hpp`: keep them in sync.
  Title text color still switches instantly.

Patches apply in file-name order; each is a diff against the tree with the
previous ones applied.

## Build + install

    ./build.sh      # clones into ~/.cache/pixdecor-patch, applies *.patch, builds
    cp ~/.cache/pixdecor-patch/src/build/src/libpixdecor.so \
       ~/.local/lib/wayfire/libpixdecor-patched-rN.so

`plugins =` loads it by full path in place of `pixdecor` (options stay in
`[pixdecor]`, metadata comes from the system package). Bump rN for every
hot-load. **`exports.map` is essential**: Wayfire dlopen()s plugins
RTLD_GLOBAL and the stock libpixdecor.so stays mapped once it has been loaded
(until Wayfire restarts), so a build exporting its C++ symbols silently runs
the stock code. `build.sh` prints the export count; it must be 2.

Rebuild after every Wayfire or wayfire-plugins-extra update (if pixdecor
upstream changed, bump `REV` and re-check the patch applies). Undo: put
`pixdecor` back in `plugins =`.
