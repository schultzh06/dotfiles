# round-corners

Rounded window corners that keep the decoration outline. pixdecor's own
`overlay_engine = rounded_corners` clips the border at the corners; this
plugin instead draws each window through a shader that cuts the corners of
the view geometry and draws the whole outline on top along the curve, at the
decoration's side-border width, in `border_color_active` /
`border_color_inactive`. Because the outline is separate, pixdecor's
titlebar (macOS-style, traffic lights on the left) uses calmer colors:
focused = `@accent_tile@`, unfocused = mantle (`profiles/flat.ini`).
Undecorated (CSD) windows are just rounded; their shadows are left alone.

Not applied to fullscreen windows (no transformer at all, so direct scanout
still works) or maximized ones (`round_maximized`). Options in
`[round-corners]`: `radius` (default 8), `round_maximized`,
`border_color_active` (`@accent@` via the profile), `border_color_inactive`,
`fade_duration` (focus fade of the outline, default `150ms linear`; the
patched pixdecor reads it too for the titlebar, see `fade.hpp`).


## Build + install

    meson setup build && ninja -C build
    cp round-corners.xml ~/.local/share/wayfire/metadata/
    cp build/libround-corners.so ~/.local/lib/wayfire/libround-corners-rN.so

Loaded by full path in `plugins =`. Same rules as layer-slide: bump rN for
every hot-loaded rebuild, call `wayfire/reload-config-metadata` after adding
options, rebuild after every Wayfire update. Undo: remove it from `plugins =`.
