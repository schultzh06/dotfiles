# CLAUDE.md

Guidance for Claude Code when working anywhere in `~/.config` (Arch Linux desktop dotfiles).

## Ground rules

- **Never kill or disrupt the session without asking.** Ask before restarting Wayfire/Hyprland, logging out, restarting greetd/uwsm, or anything else that would end the session. Same for synthetic input (wtype/ydotool/virtual pointers, focusing or moving windows, fullscreening, switching workspaces) — only when explicitly OK'd.
- **Restarting Quickshell is always fine**, and usually unnecessary: it hot-reloads on file save. `wf-profile restart-shell` (Super+Shift+R) restarts it properly.
- **Catppuccin Mocha everywhere.** Any new theme, config or UI matches Mocha and, where it has an accent, follows the live accent (see below) instead of hardcoding one.
- **Keep profiles isolated.** Each Quickshell config / compositor setup must stay independently runnable: don't edit `quickshell/` (Hyprland) or `hypr/` while working on the Wayfire flat setup, or vice versa.
- Screenshots: `grim -o eDP-1 file.png` (laptop panel; `DP-2` when the external monitor is connected). Use the scratchpad, not `~`.

## Machine

Lenovo Slim Pro 7 14ARP8: AMD Radeon 680M (drives the eDP panel, card1) + NVIDIA RTX 3050 Laptop (runtime-D3 dGPU). 2560×1600 panel. Hostname `arch-slim`. Boot: systemd-boot → Plymouth → greetd (tuigreet; `[initial_session]` autologins into niri via `uwsm start -e -D niri -N Niri -- niri --session`). LUKS with YubiKey FIDO2 unlock. Suspend is `systemctl suspend-then-hibernate` (16G /swapfile, 2h delay).

Hardware gotchas (details in Claude's memory notes):
- Don't poll the NVIDIA GPU (`nvidia-smi` etc.) — waking it from D3 can wedge it and break suspend until reboot.
- Keep nvidia modules **out** of `/etc/mkinitcpio.conf` MODULES (breaks hibernate resume); amdgpu stays.

## Desktop: Hyprland (laptop daily) + Wayfire

**Hyprland is now the laptop's daily driver** (scrolling layout; lavender accent everywhere on its side: `hypr/`, `quickshell/`, `mako/config`, `wofi/style.css`, `wlogout/style.css` + `wlogout/icons/lavender/`). Wayfire's flat profile is still kept runnable. The old Wayfire "mac" profile was deleted; `flat` is the only profile.

| Path | What |
| --- | --- |
| `wayfire.ini` | Wayfire config. Live-reloads on save. Edited by hand only; `wcm` was uninstalled (it rewrote the whole file and dropped `[output:NAME]` sections). |
| `wayfire/wf-profile` | Profile/accent switcher (on PATH via `~/.local/bin`). `wf-profile flat`, `wf-profile accent <mocha-name>`, `wf-profile restart-shell`. |
| `wayfire/profiles/flat.ini` | Keys that differ per profile, written into `wayfire.ini` on apply. `@accent@` → accent hex. `current` = active profile name. |
| `wayfire/profiles/accent` | **The accent** (a Mocha color name). Read live by quickshell-flat `Theme.qml`, tmux `accent.sh`, and the Claude Code statusline. |
| `wayfire/profiles/templates/` | Sources for `mako/flat`, `wofi/flat.css`, `wlogout/flat.css`, `starship-flat.toml` — those outputs are **generated** on every apply/accent change; edit the templates. |
| `wayfire/plugins/` | Custom Wayfire plugins: `layer-slide` (slide/fade for layer surfaces by namespace, genie minimize, `unlock-options` IPC), `swipe-gestures`. Built `.so` files live in `~/.local/lib/wayfire/` with versioned names. |
| `wayfire/edp-toggle`, `cube-goto` | Super+F7 internal panel toggle; cube rotate to workspace N. |
| `wayfire/xwayland-cursor` | `xwayland_startup_script`: sets XWayland's root cursor to themed `left_ptr` (otherwise X clients without their own cursor, e.g. Minecraft, show the built-in X). |
| `wayfire/grab-stranded` | Super+Shift+G: moves windows preserve-output left detached (their output unplugged, output-id = none) onto the focused output. |
| `quickshell-flat/` | The flat profile's shell (bottom panel + sidebar). Has its own detailed `CLAUDE.md` — read it before editing. |
| `quickshell/`, `hypr/` | Hyprland's shell and config (`hyprland.lua`, hyprlock, hypridle). `hypr/hypridle-wayfire.conf` + `hypr/scripts/idle-wayfire.sh` are the Wayfire copies. |
| `niri/`, `quickshell-niri/` | niri config (`config.kdl`, translated from `hyprland.lua`; `edp-toggle`) and its shell, a port of `quickshell/` fed by `niri msg --json event-stream` (has its own `CLAUDE.md`). niri reuses `hypr/hypridle-wayfire.conf` (wlopm works there) and the hyprlock config; started via `uwsm start -e -D niri -N Niri -- niri --session`. niri can't animate layer surfaces (no `layer-open`), so niri's launchers use `wofi/niri.css`, which animates itself with delayed GTK CSS keyframes (wofi blocks ~200ms after mapping); mako can't animate at all. |

Wayfire gotchas:
- The `wayfire/set-config-options` IPC **locks** the options it sets: later `wayfire.ini` edits to them are ignored until Wayfire restarts. Don't use it for temporary tests; release with `layer-slide/unlock-options`.
- Only one hypridle may run: `systemd/user/hypridle.service.d/not-wayfire.conf` keeps the systemd one out of Wayfire and niri (both autostart their own).
- `preserve-output` must stay in `[core] plugins` (keeps window placement across suspend).
- Wayfire hides the whole Top layer under a fullscreen window — anything that should stay visible or animate there needs the Overlay layer.

## Look-alike configs (follow the quickshell-flat panel style)

Flat `surface0` "pills" with a colored underline/edge, Mocha palette, the live accent:
- tmux: `~/.tmux.conf` holds the keybinds and sources `tmux/lavender.conf` (default: flat pills like `flat.conf`, in the rounded `starship.toml`'s colors, fixed lavender; glyphs written via escapes). `tmux/rounded.conf` is the powerline-cap variant; `tmux/flat.conf` is the Wayfire-flat theme + `tmux/accent.sh` (re-run on client focus/attach; also sets the thumbs hint color). `tmux/keys.sh` is the `prefix ?` fuzzy keybind picker (Enter replays the key with `send-keys -K`). Plugins via TPM in `~/.tmux/plugins/` (not tracked): vim-tmux-navigator, resurrect, yank, sessionx, thumbs, open, extrakto. **tmux-thumbs carries a local patch** (`src/view.rs`: dim overlay0 backdrop) and is built with `cargo build --release --target-dir=target` in its folder.
- `~/.claude/statusline.sh` — Claude Code statusline.
- `kitty/` — `mocha.conf` colors, `background_opacity 0.9`; `wayfire-profile.py` (via `geninclude`) adds flat-profile-only padding.
- Also themed: `mako`, `wofi`, `wlogout`, `btop`, `cava`, `yazi`, `zathura`, `fastfetch`, `starship*.toml`, `gtk-3.0/4.0`, `nvim`.

## Dotfiles repo

Bare repo at `~/.dotfiles` with the work tree at `~` (remote `git@github.com:schultzh06/dotfiles.git`), used through the zsh alias `dotfiles` (`git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME`). `~/README.md` describes the setup for the repo — keep it in sync when adding major pieces. The user commits and pushes themselves — don't commit to it unless asked. Don't create nested git repos inside tracked folders (e.g. as a pre-refactor snapshot): `dotfiles add` would then store a broken pointer instead of the files.
