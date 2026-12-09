# CLAUDE.md

Guidance for Claude Code when working anywhere in `~/.config` (Arch Linux desktop dotfiles).

## Ground rules

- **Never kill or disrupt the session without asking.** Ask before restarting Wayfire/Hyprland, logging out, restarting greetd/uwsm, or anything else that would end the session. Same for synthetic input (wtype/ydotool/virtual pointers, focusing or moving windows, fullscreening, switching workspaces) — only when explicitly OK'd.
- **Restarting Quickshell is fine unless the screen is locked**, and usually unnecessary: it hot-reloads on file save. `wf-profile restart-shell` (Super+Shift+R) restarts it properly and refuses while locked (killing the lock client shows Wayfire's 💥 crashed-lock screen until the respawned shell re-locks). It runs under `quickshell-flat/scripts/run.sh`, which respawns a dead `qs`.
- **Catppuccin Mocha everywhere** (except KDE Plasma, which uses **Rosé Pine Moon**). Any new theme, config or UI matches Mocha and, where it has an accent, follows the live accent (see below) instead of hardcoding one.
- **Keep profiles isolated.** Each Quickshell config / compositor setup must stay independently runnable: don't edit `quickshell/` (Hyprland) or `hypr/` while working on the Wayfire flat setup, or vice versa.
- Screenshots: `grim -o DP-1 file.png`. Use the scratchpad, not `~`.

## Machine

Desktop `arch-matx` (moved from the Lenovo Slim Pro 7 laptop in Nov 2026, same 2TB drive): Gigabyte B850M EAGLE WIFI6E, Ryzen 9 9900X (Radeon 610M iGPU), RX 9070 XT, 32GB. All-AMD, NVIDIA driver removed. Monitors: `DP-1` 1920×1080 @ 239.76 Hz (main) and `DP-2` 1920×1080 @ 144 Hz rotated to portrait (`transform = 90`, right of DP-1). Wayfire's blur is broken on the rotated output (see quickshell-flat/CLAUDE.md). Boot: systemd-boot → Plymouth → greetd (tuigreet; `[initial_session]` autologins into Wayfire via `uwsm`). LUKS with YubiKey FIDO2 unlock. Suspend is plain `systemctl suspend` (switched from suspend-then-hibernate in Nov 2026); hibernate still works manually (`systemctl hibernate`, 32G /swapfile). Restic backups run daily to B2 (`restic-backup.timer`, system unit; backs up `/etc`, `/home`, `/var/lib/sbctl`).

Leftover laptop bits that are harmless here: `wayfire/edp-toggle` (unbound), brightness/kbd-backlight sliders (hidden with no backlight device), the battery idle schedule (`idle-wayfire.sh` treats no battery as AC).

## Desktop: KDE Plasma (daily), Wayfire + Hyprland (kept)

**KDE Plasma 6 is the daily driver since 2026-11-28 (for now).** Before that it was Wayfire (flat profile); Wayfire and Hyprland configs stay intact and runnable for when they get booted. The old Wayfire "mac" profile was deleted; `flat` is the only profile.

| Path | What |
| --- | --- |
| `wayfire.ini` | Wayfire config. Live-reloads on save. Edited by hand only; `wcm` was uninstalled (it rewrote the whole file and dropped `[output:NAME]` sections). |
| `wayfire/wf-profile` | Profile/accent switcher (on PATH via `~/.local/bin`). `wf-profile flat`, `wf-profile accent <mocha-name>`, `wf-profile restart-shell`. |
| `wayfire/profiles/flat.ini` | Keys that differ per profile, written into `wayfire.ini` on apply. `@accent@` → accent hex, `@accent_tile@` → accent 18% over mantle. `current` = active profile name. |
| `wayfire/profiles/accent` | **The accent** (a Mocha color name). Read live by quickshell-flat `Theme.qml`, tmux `accent.sh`, and the Claude Code statusline. |
| `wayfire/profiles/templates/` | Sources for `wofi/flat.css`, `wlogout/flat.css`, `starship-flat.toml` — those outputs are **generated** on every apply/accent change; edit the templates. |
| `wayfire/plugins/` | Custom Wayfire plugins: `layer-slide` (slide/fade for layer surfaces by namespace, genie minimize, `unlock-options` IPC), `swipe-gestures`, `round-corners` (rounded window corners; draws the window outline itself in `[round-corners]` colors so pixdecor's macOS-style titlebar can use the calmer `@accent_tile@`; skips fullscreen/maximized), `pixdecor-patch` (pixdecor built from source with local patches, loaded by path instead of the stock `pixdecor`; see its README, `exports.map` is required). Built `.so` files live in `~/.local/lib/wayfire/` with versioned names. |
| `wayfire/wf-vrr` | Steam launch wrapper (`wf-vrr -r 120 %command%`): sets `vrr = true` on DP-1 in `wayfire.ini` while the game runs (inside gamescope, `-r` = frame cap; `-G` = no gamescope), restores on exit, refcounted. Wayfire's `vrr` has no fullscreen-only mode and the G40B flickers with VRR on the desktop, so the ini keeps `vrr = false`. Leave FreeSync on in the monitor OSD (toggling it re-plugs the monitor and moves windows to DP-2). |
| `wayfire/edp-toggle`, `cube-goto` | Laptop internal panel toggle (unbound on the desktop); cube rotate to workspace N. |
| `wayfire/xwayland-cursor` | `xwayland_startup_script`: sets XWayland's root cursor to themed `left_ptr` (otherwise X clients without their own cursor, e.g. Minecraft, show the built-in X). |
| `wayfire/power-menu` | Super+Escape: wlogout with buttons on the focused output (`-P` = GDK monitor index matched by position; portrait gets `-b 2` + computed margins) and `wlogout/layout-flat` (shared `layout` copy whose Suspend runs `quickshell-flat/scripts/suspend.sh`; Hyprland keeps using `layout`). |
| `wayfire/grab-stranded` | Super+Shift+G: moves windows preserve-output left detached (their output unplugged, output-id = none) onto the focused output. |
| `quickshell-flat/` | The flat profile's shell (bottom panel + sidebar + app launcher grid on Super+R; wofi `flat.sh` is only its fallback). Has its own detailed `CLAUDE.md` — read it before editing. |
| `refind/` | rEFInd boot menu (diagonal-band background like the quickshell-flat panel: mirrored surface0 and crust blocks around a wide Mocha-base centre (`gen-assets.py`, shared with Plymouth), **fixed lavender** accent by request, `timeout 0`, `scanfor manual`). Source of truth here; `sudo ./install.sh` copies it to `/efi/EFI/refind/`, signs with sbctl, puts rEFInd first in BootOrder (systemd-boot stays as fallback). Entries: Windows = `firmware_bootnum` (BootNext + reset, never a chainload: BitLocker TPM), Arch UKI (LTS UKI as its submenu: F2/Insert/Tab; text menus take their color from the background's top-left pixel, kept Mocha base), Firmware = `fwsetup/fwsetup.efi` (tiny freestanding EFI app, `make -C fwsetup`; needs a `.reloc` and >16K padding or rEFInd rejects it). rEFInd 0.14.2 quirks: short `showtools` lists keep leftover defaults (padded with impossible tools); firmware entries get a badge despite `hideui badges` (blank `vol_efi.png`). Test with `refind/test-qemu.sh <outdir> [monitor cmds]` (QEMU+OVMF, `fat:` dir ESP, screenshots). Plymouth's matching theme is `~/mocha-greet/plymouth/catppuccin-mocha-flat` (`install-flat.sh`; test with `test-headless.sh`; `boot-dp1-only.sh` keeps the splash off the cloned DP-2 via `video=DP-2:d` + `dp2-redetect.service`). |
| `quickshell/`, `hypr/` | Hyprland's shell and config (`hyprland.lua`, hyprlock, hypridle). `hypr/hypridle-wayfire.conf` + `hypr/scripts/idle-wayfire.sh` are the Wayfire copies; Wayfire locks with quickshell-flat's own lock screen (`quickshell-flat/scripts/lock.sh`, hyprlock only as fallback). |

Wayfire gotchas:
- The `wayfire/set-config-options` IPC **locks** the options it sets: later `wayfire.ini` edits to them are ignored until Wayfire restarts. Don't use it for temporary tests; release with `layer-slide/unlock-options`.
- Suspend from Wayfire goes through `quickshell-flat/scripts/suspend.sh` (lock, wait for `ipc call lock isCovering`, then `systemctl suspend`). hypridle drops its sleep inhibitor as soon as `before_sleep_cmd` is spawned, so a bare `systemctl suspend` sleeps before the lock is drawn and the desktop flashes on wake; `inhibit_sleep = 3` needs a Hyprland-only protocol and disables inhibition on Wayfire.
- Only one hypridle may run: `systemd/user/hypridle.service.d/not-wayfire.conf` keeps the systemd one out of Wayfire (Wayfire autostarts its own).
- `preserve-output` must stay in `[core] plugins` (keeps window placement across suspend).
- Wayfire hides the whole Top layer under a fullscreen window — anything that should stay visible or animate there needs the Overlay layer.

## Look-alike configs (follow the quickshell-flat panel style)

Flat `surface0` "pills" with a colored underline/edge, Mocha palette, the live accent:
- `tmux/flat.conf` (theme, sourced from `~/.tmux.conf`, which holds the keybinds) + `tmux/accent.sh` (re-run on client focus/attach; also sets the thumbs hint color). `tmux/keys.sh` is the `prefix ?` fuzzy keybind picker (Enter replays the key with `send-keys -K`). Plugins via TPM in `~/.tmux/plugins/` (not tracked): vim-tmux-navigator, resurrect, yank, sessionx, thumbs, open, extrakto. **tmux-thumbs carries a local patch** (`src/view.rs`: dim overlay0 backdrop) and is built with `cargo build --release --target-dir=target` in its folder.
- `~/.claude/statusline.sh` — Claude Code statusline.
- `kitty/` — `mocha.conf` colors, `background_opacity 0.9`; `wayfire-profile.py` (via `geninclude`) adds flat-profile-only padding.
- Also themed: `mako` (Hyprland only; under Wayfire quickshell-flat is the notification daemon), `wofi`, `wlogout`, `btop`, `cava`, `yazi`, `zathura`, `fastfetch`, `starship*.toml`, `gtk-3.0/4.0`, `nvim`.

## Dotfiles repo

Bare repo at `~/.dotfiles` with the work tree at `~` (remote `git@github.com:schultzh06/dotfiles.git`), used through the zsh alias `dotfiles` (`git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME`). `~/README.md` describes the setup for the repo — keep it in sync when adding major pieces. The user commits and pushes themselves — don't commit to it unless asked. Don't create nested git repos inside tracked folders (e.g. as a pre-refactor snapshot): `dotfiles add` would then store a broken pointer instead of the files.
