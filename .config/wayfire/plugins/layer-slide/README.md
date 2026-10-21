# layer-slide

Small Wayfire plugin that extends the `animate` plugin (which must stay loaded):

- **Slide + fade for layer-shell surfaces**, chosen by namespace (app-id) in
  the `[layer-slide]` section of `~/.config/wayfire.ini` (`from_left`,
  `from_right`, `from_top`, `from_bottom`; `name` or `name:px`). Registers a
  `layer-slide` effect and tags matching views with animate's
  `open-/close-animation-type` view properties.
- **`genie` minimize effect** (`genie.hpp`, macOS magic-lamp style; render
  plumbing adapted from Wayfire's MIT-licensed squeezimize). Enable with
  `minimize_animation = genie` in `[animate]`. Tunables in `[layer-slide]`:
  `genie_duration` (keep it `linear`), `genie_bend_end`, `genie_slide_start`,
  `genie_curve`, and `genie_target_width/height` for the default target
  (bottom-centre of the screen, used when a window has no minimize hint).
- **IPC methods**:
  - `layer-slide/set-minimize-hint {"view-id", "x", "y", "width", "height"}`
    (logical px, output-local): where a window minimizes to.
  - `layer-slide/unlock-options {"options": ["section/name", ...]}`: Wayfire's
    `wayfire/set-config-options` locks every option it sets (reference-counted),
    so later wayfire.ini edits are silently ignored until Wayfire restarts.
    This releases them and re-reads the file.

## Build + install

    meson setup build && ninja -C build
    cp layer-slide.xml ~/.local/share/wayfire/metadata/
    cp build/liblayer-slide.so ~/.local/lib/wayfire/liblayer-slide-rN.so

`plugins =` in wayfire.ini loads it by full path. **Use a new file name (bump
rN) for every rebuild you hot-load into a running Wayfire**: dlopen() returns
the already-loaded copy for a path it has seen, so overwriting the same file
keeps running the old code. Delete the previous rN file afterwards.

After adding new options to the XML, install it and call the
`wayfire/reload-config-metadata` IPC method *before* loading the new build,
or its options won't exist when it starts.

Rebuild after every Wayfire update (plugins built against another version may
fail to load or crash it). Undo: remove it from `plugins =`.
