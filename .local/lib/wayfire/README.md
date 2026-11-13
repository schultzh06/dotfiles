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

`liblayer-slide-rN.so` and `libswipe-gestures-rN.so` are not patched stock plugins: they are built from `~/.config/wayfire/plugins/layer-slide/` and `~/.config/wayfire/plugins/swipe-gestures/` (see their READMEs) and must be rebuilt the same way after a Wayfire update.
