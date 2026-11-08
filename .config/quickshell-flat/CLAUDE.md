# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A [Quickshell](https://quickshell.org) (QML/Qt6) configuration for **Wayfire**, providing a single flat bottom panel (Arch tile, now-playing, quick toggles, taskbar, compact stats, status pills, power) and a slide-out sidebar, styled in Catppuccin Mocha with a switchable accent. Quickshell version installed: 0.3.2 (`quickshell --version`). This is not a compiled project — there is no build step; QML is interpreted at launch.

This is the **flat** (Archcraft-inspired) Wayfire profile's shell, descended (via a since-deleted macOS-style Wayfire profile) from the Hyprland shell at `~/.config/quickshell/`. That one must not be edited from here — each must stay independently runnable. The old Bar + Dock were replaced by `Panel.qml`; workspaces are deliberately not shown.

**Profiles:** `wf-profile flat` (the only profile left) (`~/.config/wayfire/wf-profile`, on PATH) rewrites the keys listed in `~/.config/wayfire/profiles/<name>.ini` into `wayfire.ini` and restarts the matching shell. `wf-profile accent <catppuccin-name>` writes `~/.config/wayfire/profiles/accent`; `Theme.qml` watches that file (FileView `textChanged`) so `Theme.accent` recolors live, and wf-profile re-applies the profile so window borders (`@accent@` in flat.ini) follow. A profile's `[templates]` section renders accent-filled styles: the flat profile's `~/.config/mako/flat`, `~/.config/wofi/flat.css` and `~/.config/wlogout/flat.css` are **generated** from `~/.config/wayfire/profiles/templates/` — edit the templates, not the outputs. kitty gets per-session tweaks (flat-profile padding) from `~/.config/kitty/wayfire-profile.py` via `geninclude`, so Hyprland is unaffected.

Companion configs, for context on the wider desktop:
- `~/.config/wayfire.ini` — Wayfire config (keybinds, plugins, outputs, autostart). Live-reloads on save. Edited by hand only (`wcm` was uninstalled: it rewrote the whole file and dropped hand-added `[output:NAME]` sections).
- `~/.config/hypr/hypridle-wayfire.conf` + `scripts/idle-wayfire.sh` — Wayfire copies of the Hyprland idle setup (wlopm instead of hyprctl for screen off/on).

## Running / testing

There's no test suite. "Testing" means launching the shell against the live Wayfire session and inspecting behavior. Wayfire's `[autostart]` starts it as `qs -p ~/.config/quickshell-flat` while the flat profile is active. Because `~/.config/quickshell/shell.qml` exists, Quickshell ignores named subconfigs there — this config must always be launched by path (`-p`), never `-c`.

```bash
qs -p ~/.config/quickshell-flat   # foreground; Ctrl-C to stop
```

- **Syntax/type-check without watching it run**: `timeout 5 quickshell -p .../shell.qml` and read stdout — it prints `INFO: Configuration Loaded` on success, or `ERROR:`/`WARN:` lines (QML parse errors, binding loops, deprecation notices) on problems. This is fast and doesn't require a display.
- **Editing while a real instance is running**: quickshell hot-reloads on file save (`INFO: Reloading configuration...` appears in its output). No restart needed for most changes; a full kill+relaunch is only needed after editing `pragma` lines (`UseQApplication`, `IconTheme`) at the top of `shell.qml`, since those are process-start-time flags.
- **Runtime logs**: each run gets a fresh dir at `/run/user/1000/quickshell/by-id/<id>/` with `log.qslog` (binary) and `log.log` (readable). `quickshell ipc show` lists live IPC targets from a running instance if you need to check one is up.
- **Wayfire state**: `scripts/wayfire-bridge.py` can be run by hand (`python3 -I scripts/wayfire-bridge.py`) to watch the exact snapshots the shell receives, and accepts the same stdin commands.

### The IPC trick for interactive testing

Synthetic cursor/keyboard input is unreliable for testing. **The reliable technique used throughout this config's development**: temporarily add an `IpcHandler { target: "somename"; function foo(arg: string): string { ...; return "result"; } }` block (needs `import Quickshell.Io`) exposing whatever internal state/action you need to poke, then drive it from the shell:

```bash
quickshell ipc call somename foo bar
```

This lets you flip properties, call functions, and read back computed state directly — far more precise than screenshots or cursor simulation. **Always remove the IpcHandler (and the now-unneeded `Quickshell.Io` import) before considering a change finished** — none should ship in the committed config. Grep for `IpcHandler` before wrapping up if unsure one wasn't left behind.

When adding a debug handler to a per-screen component, include the screen name in the target (hyphens → underscores, e.g. `paneldebug_DP_2`) so monitor instances don't collide.

Screenshots (`grim -o <output> file.png`, outputs are `DP-2` and `eDP-1`) are the fallback for visual-only concerns (colors, spacing, icon rendering) but are comparatively expensive: cross-monitor combined screenshots (`grim` with no `-o`) are scaled by some ratio that is **not** any single monitor's DPI scale, so pixel math against them is unreliable — always screenshot one output at a time with `-o` when precision matters.

## Architecture

### One surface per monitor: the panel

`shell.qml` instantiates one bottom-anchored `PanelWindow` per screen (`Variants { model: Quickshell.screens }`) holding `Panel.qml`. The window is `Theme.panelHeight + Theme.tooltipReserve` tall with `exclusiveZone: Theme.panelHeight` and `mask: Region { item: panel }`: the reserved space *above* the panel is where tooltips paint (see "Surfaces can't paint outside their own buffer" below) and stays click-through. The panel window is on the **Overlay** layer: Wayfire hides the whole Top layer the moment a fullscreen window is on top, so on Top the panel would vanish instead of animating. While the output's focused window (`Wayfire.focusedOn`: the active one if it's here, else the most recently focused on that workspace) is fullscreen (`fullscreenShown`; alt-tabbing to a window over it brings the panel back), the panel slides off the bottom edge (animated `anchors.bottomMargin`; the mask region moves with it) and any menu/sidebar on that screen closes; opening the sidebar (or a menu) there afterwards slides it back up until that closes (`panelHidden`). Being above the Top-layer catcher, the panel window carries its own catcher `MouseArea` that only closes the open menu/sidebar. The taskbar menu (`TaskMenu`) and the quick toggles' dropdowns (`BarDropdown`, used by all four of `Vpn`/`PowerProfile`/`Idle`/`BluetoothPill`) are their own Overlay-layer `PanelWindow`s tracked in `MenuState` (`entry` or `dropdown`, plus `screenName`), not grabFocus `PopupWindow`s — Wayfire didn't reliably dismiss those. The shared catcher (below) closes them on any outside click. `BarDropdown` places itself above its pill from the owning window's anchors/margins (layer-shell has no window position) and uses `ExclusionMode.Ignore` so its margins count from the screen edge. Clicks inside the sidebar don't reach the catcher, so the sidebar has a top-level press-through `MouseArea` that closes an open dropdown; `MenuState.toggleDropdown` ignores a reopen of the same pill within 400ms of that close.

### The sidebar

`Sidebar.qml`, shown per screen while `SidebarState.openOn` equals that screen's name (toggled by the Arch tile and `qs -p ~/.config/quickshell-flat ipc call sidebar toggle` = Super+A, which picks the focused window's screen). It's an Overlay-layer `PanelWindow` anchored bottom-left above the panel, capped to the screen height (contents scroll in a Flickable), with `WlrKeyboardFocus.OnDemand` only so Escape closes it. Outside clicks close it via a separate transparent full-screen **catcher** `PanelWindow` (Top layer, below the Overlay-layer panel, which has its own catcher `MouseArea`) — layer-shell has no popup-style grab here. Sections: header + search (runs `Theme.launcherCommand`), `MediaCard`, quick-toggle tiles (the same `Vpn`/`PowerProfile`/`Idle`/`BluetoothPill` modules; the whole tile forwards clicks to its pill), `SliderRow`s for volume and `BacklightSlider`s (brightnessctl; screen + `platform::kbd_backlight`). Sliders ignore the wheel on purpose (it scrolls the sidebar instead); `SliderRow.steps` snaps, and `BacklightSlider` sets it to the device max when that's ≤ 10 (the keyboard backlight is 0/1/2 → 0/50/100%), system sparklines, the pinned-apps grid (every pin; favorites underlined), `NotificationList`, `PowerActions` (logout/reboot/poweroff/Windows need a second click within 3s; Windows runs `/usr/local/bin/reboot-windows` via passwordless sudo: sets EFI BootNext to Windows Boot Manager, skipping systemd-boot's BitLocker reboot).

### Singletons (`pragma Singleton`, registered in `qmldir`)

- **`Wayfire`** — all compositor state and actions. Wayfire's IPC socket (needs the `ipc` + `ipc-rules` plugins) speaks length-prefixed binary JSON, which `Process`/`SplitParser` can't, so `scripts/wayfire-bridge.py` holds the socket and prints one `{outputs, views}` JSON snapshot per line on every change (throttled to 20/s, deduplicated); commands go back over its stdin. Exposes `outputs`, `views`, `output(name)`, `view(id)`, `viewsOnActiveWorkspace(name)`, `focus(view)`, `close(view)`, `setWorkspace(name, x, y)`. Snapshots are fresh JS objects every time — key anything long-lived on `view.id`, never object identity.

- **`Theme`** — Catppuccin Mocha palette, the live accent (see Profiles above), and all layout constants (panel/pill sizes, animation durations/easings). Any new module should pull constants from here rather than hardcoding.
- **`SysStats`** — polls `scripts/sysstats.sh` every 2s via `Quickshell.Io.Process`, exposes CPU/mem/temp/network as reactive properties plus rolling history arrays for the sidebar's sparkline graphs.
- **`DockPins`** — pinned apps and their persistence to `dock-pins.json` (via `FileView`).
- **`Apps`** — taskbar entries: `DockPins` merged with running `Wayfire.views` grouped per app (`effectiveGroupKey` holds the class aliasing: kitty variants, Yazi, Bitwarden), computed once for all monitors and only reassigned when the signature (app keys + view ids, not titles) changes. Also `viewsOnWorkspace(entry, outputName)` (an entry's live views on that output's current workspace) and `activate(entry, outputName)` (launch / focus / cycle / minimize-if-focused, over that workspace's windows only), `launch`, `pin`, `unpin`. Entries' `toplevels` are stale snapshots between rebuilds — read live state with `Wayfire.view(id)`.
- **`MediaState`** — active MPRIS player (title/artist/album/art, `position` sampled once a second, `length`) and one cava process (`cava/cava.conf`; `bars` must equal `Theme.visualizerBarCount`) feeding `levels` to every `Visualizer` — the panel shows a 6-bar downsample, the sidebar all 12.
- **`SidebarState`** — which screen's sidebar is open. Closing it also closes any `MenuState` menu.
- **`MenuState`** — the one open taskbar menu or quick-toggle dropdown (see the panel section).

Files in `modules/` are plain (non-singleton) components; the root directory's `qmldir` only lists the singletons plus `Panel` — everything in `modules/` resolves via QML's implicit same-directory import, importable from the root as `import "./modules" as Modules`.

### Panel modules

Every status item wraps `modules/Pill.qml`: flat `surface0` background, a `Theme.underlineHeight` accent line (`underline`, `underlineColor`), hover/click/right-click/wheel signals, an upward tooltip (`tooltipAlignLeft` for pills at the left end), and an animated `implicitWidth` with clipped content. The four quick toggles (`Vpn`, `PowerProfile`, `Idle`, `BluetoothPill`) are rendered without their own underline/background inside one shared group pill in `Panel.qml`.

Data sources, by module:
- `Taskbar` — `Apps` entries filtered to favorites (`taskbar: true` pins, toggled from the right-click menu's "Show in Taskbar") plus anything with a window on this screen's current workspace (per-screen `screenName`; other running apps collapse to zero width with an animated width/opacity, not filtered from the model, so workspace switches don't recreate delegates and neighbours slide over; `TaskMenu` lists the same workspace-scoped windows); underline = accent for the app owning the focused window, dim for running, none for idle pins. `StateBadge` corner badges mark windows that are always on top (pin, top-right; Super+T) or sticky (∞, top-left; Super+Shift+P), from the views' `onTop`/`sticky` (wm-actions state via the bridge); `TaskMenu` rows and `TaskPreview` cards show the same badges per window. Right click reuses `DockContextMenu` (Taskbar provides the `closeMenu`/`pinApp`/`unpinApp` callbacks it expects).
- `NowPlaying` — `MediaState`; title · artist (album in the tooltip) plus a small `Visualizer`; click play/pause, scroll next/previous.
- `StatsPill` — `SysStats` CPU %, RAM %, temperature as plain numbers; click opens btop (`btop-float` kitty).
- `NotificationList` (sidebar) — `makoctl history -j` polled while open; mako still draws popups. mako can't delete history, so Clear/× only hide entries in memory.
- `Volume` — `Quickshell.Services.Pipewire` (needs a `PwObjectTracker` before `.audio.volume/.muted` are valid).
- `Battery` — `Quickshell.Services.UPower`. **`UPowerDevice.percentage` is a 0–1 fraction, not 0–100.**
- `Network`, `StatsPill`, sidebar system section — `SysStats`.
- `Tray` — `Quickshell.Services.SystemTray`.
- `ArchMenu` — toggles the sidebar; `Clipboard` — clipse in the `clipse-float` kitty window (same as Super+Shift+V); `PowerButton` — wlogout (flat style).

## Hard-won gotchas (read before touching geometry/positioning code)

- **wlr-layer-shell surfaces cannot paint outside their own buffer.** Anything meant to visually overflow a panel (tooltips, magnified dock icons) requires the *window* to be sized larger than the visible content, with `exclusiveZone` and an explicit `mask: Region {}` covering only the actually-interactive part. Search for `Theme.tooltipReserve` for the established pattern before adding a new kind of overflow.
- **Wayfire view geometry is relative to its output's *current* workspace**, in logical px (same space as output width/height — no scale conversion). A view on another workspace sits off-screen by whole output sizes; the bridge derives each view's `wsX`/`wsY` from where its center falls. Focusing a view on another workspace needs an explicit `vswitch/set-workspace` first (the bridge's `focus` command does this, and un-minimizes too).
- **No per-window capture on Wayfire** (no ext-foreign-toplevel-image-capture-source), so `ScreencopyView` can't show window thumbnails — the context menu shows app icons instead.
- **`PopupAnchor`'s `window` and `item` properties fight each other depending on assignment order**: setting `.window` internally clears `.item` (it calls `setItem(nullptr)`), but setting `.item` alone auto-resolves the window non-destructively. Prefer setting `anchor.item` only; if both are needed, set `.window` *before* `.item` in source order (QML evaluates grouped-property assignments in that order here).
- **`PopupWindow.grabFocus` is not compatible with a `visible` binding**, and on Wayfire it doesn't reliably dismiss on outside clicks either. Prefer an Overlay-layer `PanelWindow` registered in `MenuState` (see `BarDropdown`). `DockContextMenu` still uses the old pattern: `grabFocus: true; visible: false`, set `visible` imperatively when the open-state changes, and in `onVisibleChanged` sync a compositor-side dismiss back (`if (!visible && open) dismiss()`).
- **Icon theme**: `Quickshell.iconPath()`/`IconImage` resolve through `QIcon::fromTheme()`, which is not guaranteed to pick up the desktop's configured GTK icon theme (e.g. Papirus-Dark) automatically under Quickshell's minimal Wayland QPA. Force it explicitly with `//@ pragma IconTheme Papirus-Dark` at the top of `shell.qml` rather than relying on ambient theme detection.
- **`FileView.loaded`'s change notification is `loadedOrAsyncChanged`, not `loadedChanged`** — QML's implicit `onLoadedChanged` handler will silently never fire. Use `Connections { function onLoadedOrAsyncChanged() { if (!view.loaded) return; ... } }` (see `DockPins.qml`).
- **`quickshell` processes reliably exit with a nonstandard code (observed as 144) when killed**, including by normal `pkill`/Ctrl-C during testing — this is quickshell's own crash handler re-raising a signal on termination, not a real crash. Don't treat a nonzero exit alone as evidence of a bug; check the actual log output.
- **The sidebar's open/close animation is not in QML**: Wayfire's custom `layer-slide` plugin (`~/.config/wayfire/plugins/layer-slide`) slides + fades the `quickshell-sidebar` layer surface in from the left (rules in `[layer-slide]` of `~/.config/wayfire.ini` itself, not a profile, so edits live-reload). The same plugin animates mako (`notifications`, from the right) and wofi (from the bottom).
