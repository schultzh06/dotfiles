# swipe-gestures

Small Wayfire plugin for touchpad swipes Wayfire can't bind by itself
(`swipe left 3` in an activator only fires for touchscreens):

| Swipe | Does |
|---|---|
| `fingers` (3) left/right | rotates the `cube` (must stay loaded) one workspace; the cube follows the fingers, then eases to the next face past `threshold` or on a flick, otherwise back |
| `fingers` up | `up_method` over IPC (default `expo/toggle`) |
| `fingers` down | `down_method` (default `scale/toggle`) |
| `volume_fingers` (4) up/down | runs `volume_up` / `volume_down` once per `volume_step_distance` of travel |
| `volume_fingers` right/left | runs `media_next` / `media_prev` (playerctl) once per swipe |

vswipe stays loaded but must not take `volume_fingers` swipes: keep
`vswipe/enable_horizontal` and `enable_vertical` false, or both act on the same swipe.

The cube is driven through its private `cube_control_signal` (the idle
screensaver's hook), whose struct is copied into `swipe-gestures.cpp` --
recheck it against `plugins/cube/cube-control-signal.hpp` after a Wayfire update.

Options go in `[swipe-gestures]` in wayfire.ini (see `swipe-gestures.xml`);
they apply live.

## Build + install

    meson setup build && ninja -C build
    cp swipe-gestures.xml ~/.local/share/wayfire/metadata/
    cp build/libswipe-gestures.so ~/.local/lib/wayfire/libswipe-gestures-rN.so

Same rules as layer-slide: `plugins =` loads it by full path, use a new rN
file name for every rebuild hot-loaded into a running Wayfire (and delete the
old one), install the XML and call `wayfire/reload-config-metadata` before
loading a build with new options, and rebuild after every Wayfire update.
Undo: remove it from `plugins =`.
