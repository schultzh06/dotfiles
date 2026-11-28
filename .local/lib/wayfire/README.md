# Patched Wayfire plugins

`libmove-dragfix.so`, `libexpo-dragfix.so` and `libscale-dragfix.so` are built from the Wayfire 0.11.0 source
with `move-drag-visibility.patch` applied, and loaded by full path from the
`plugins =` line in `~/.config/wayfire.ini` in place of `move`, `expo` and `scale`.

**Why:** while dragging a window, Wayfire marked it visible on *every* output, so
clients were told to use the highest output scale (eDP-1's 1.6) for the whole drag.
kitty re-rendered its text on grab and again on release when dragged on DP-2 (1.0).
The drag node lives at the scene root, so it gets a render instance on every output, and every surface render instance sends `wl_surface.enter` for its output. The patch only marks dragged views visible on outputs they overlap when the drag starts (they still render everywhere).

**Undo:** put `move expo scale` back in the `plugins =` line.

`libexpo-dragfix-rN.so` additionally has `expo-gradient.patch` applied (on top of
`move-drag-visibility.patch`): an animated Catppuccin gradient drawn over
`expo/background` in the space around the workspace previews. It only touches
`expo.cpp` (plus a new `expo-gradient.hpp`), not the shared workspace wall, and
wraps expo's classes in an anonymous namespace so a rebuild hot-loads under a new
rN name without binding to the running copy. `libexpo-dragfix.so` is the earlier
build without the gradient: point `plugins =` back at it to drop the effect.

**After a Wayfire update:** these must be rebuilt from the matching Wayfire source
(`meson setup build -Duse_system_wlroots=enabled -Duse_system_wfconfig=enabled
-Dvulkan_effects=false -Dtests=disabled`, then
`ninja -C build plugins/single_plugins/libmove.so plugins/single_plugins/libexpo.so
plugins/scale/libscale.so`, copied here as `lib*-dragfix.so` under a new name so a running Wayfire never has a loaded file overwritten), or removed from the plugin list. Plugins built against
an older Wayfire may fail to load or crash it.

From r8, `libexpo-dragfix-rN.so` also has `expo-labels.patch` (on top of both; r9 adds the fade):
a card at each workspace preview's top-left with the workspace number, its
quickshell-flat name (if renamed) and the icon of every app with a window on
that workspace (apps whose windows there are all minimized are dimmed). It reads
`$XDG_RUNTIME_DIR/quickshell-flat/expo-labels.json` (accent, names, app-id ->
PNG icon paths; written by quickshell-flat's `ExpoLabels.qml`) each time expo
opens; window lists come live from the workspace set. The labels fade in once the zoom-out finishes and fade out as soon as a workspace is chosen. Also only `expo.cpp` plus
a new `expo-labels.hpp`. **Undo:** point `plugins =` back at `libexpo-dragfix-r7.so`.
Apply order: `move-drag-visibility.patch`, `expo-gradient.patch`, `expo-labels.patch`.

`liblayer-slide-rN.so` and `libswipe-gestures-rN.so` are not patched stock plugins: they are built from `~/.config/wayfire/plugins/layer-slide/` and `~/.config/wayfire/plugins/swipe-gestures/` (see their READMEs) and must be rebuilt the same way after a Wayfire update.

`libwobbly-hzfix-rN.so` is the stock `wobbly` plugin with `wobbly-hz.patch`
applied, loaded in place of `wobbly`. **Why:** upstream advances the spring
model by a fixed 16 ms per frame until the window has velocity (grab and
release), so that phase runs ~3.8x real time at 240 Hz vs ~2.3x at 144 Hz and
windows wobbled visibly less on DP-1. The patch always steps by real elapsed
time, and integrates at 120 Hz (`WOBBLY_STEP_HZ`) instead of upstream's fixed
15 ms (~66 Hz) steps, with each step scaled so friction/spring_k feel the same;
on DP-1 the shape now changes every other frame instead of every 3-4. It also links with `-Wl,-Bsymbolic` so the plugin's (global, C) wobbly
functions bind to its own copy when hot-loaded next to an older one.
Build target: `ninja -C build plugins/wobbly/libwobbly.so`. **Undo:** put
`wobbly` back in the `plugins =` line.
