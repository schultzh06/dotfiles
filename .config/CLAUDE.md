# CLAUDE.md

Guidance for Claude Code when working anywhere in `~/.config` (Arch Linux desktop dotfiles).

## Ground rules

- **Never kill or disrupt the session without asking.** Ask before restarting Wayfire/Hyprland, logging out, restarting greetd/uwsm, or anything else that would end the session. Same for synthetic input (wtype/ydotool/virtual pointers, focusing or moving windows, fullscreening, switching workspaces) — only when explicitly OK'd.
- **Restarting Quickshell is always fine**, and usually unnecessary: it hot-reloads on file save. `wf-profile restart-shell` (Super+Shift+R) restarts it properly.
- **Catppuccin Mocha everywhere.** Any new theme, config or UI matches Mocha and, where it has an accent, follows the live accent (see below) instead of hardcoding one.
- **Keep profiles isolated.** Each Quickshell config / compositor setup must stay independently runnable: don't edit `quickshell/` (Hyprland) or `hypr/` while working on the Wayfire flat setup, or vice versa.
- Screenshots: `grim -o eDP-1 file.png` (laptop panel; `DP-2` when the external monitor is connected). Use the scratchpad, not `~`.

## Machine

Lenovo Slim Pro 7 14ARP8: AMD Radeon 680M (drives the eDP panel, card1) + NVIDIA RTX 3050 Laptop (runtime-D3 dGPU). 2560×1600 panel. Hostname `arch-slim`. Boot: systemd-boot → Plymouth → greetd (tuigreet; `[initial_session]` autologins into Wayfire via `uwsm`). LUKS with YubiKey FIDO2 unlock. Suspend is `systemctl suspend-then-hibernate` (16G /swapfile, 2h delay).

Hardware gotchas (details in Claude's memory notes):
- Don't poll the NVIDIA GPU (`nvidia-smi` etc.) — waking it from D3 can wedge it and break suspend until reboot.
- Keep nvidia modules **out** of `/etc/mkinitcpio.conf` MODULES (breaks hibernate resume); amdgpu stays.

## Desktop: Wayfire (daily) + Hyprland (occasional)

**Wayfire, flat profile, is the daily driver.** Hyprland still gets booted sometimes. The old Wayfire "mac" profile was deleted; `flat` is the only profile.

| Path | What |
| --- | --- |
| `wayfire.ini` | Wayfire config. Live-reloads on save. `wcm` rewrites the whole file and has dropped hand-added `[output:NAME]` sections. |
| `wayfire/wf-profile` | Profile/accent switcher (on PATH via `~/.local/bin`). `wf-profile flat`, `wf-profile accent <mocha-name>`, `wf-profile restart-shell`. |
| `wayfire/profiles/flat.ini` | Keys that differ per profile, written into `wayfire.ini` on apply. `@accent@` → accent hex. `current` = active profile name. |
| `wayfire/profiles/accent` | **The accent** (a Mocha color name). Read live by quickshell-flat `Theme.qml`, tmux `accent.sh`, and the Claude Code statusline. |
| `wayfire/profiles/templates/` | Sources for `mako/flat`, `wofi/flat.css`, `wlogout/flat.css` — those outputs are **generated** on every apply/accent change; edit the templates. |
| `wayfire/plugins/` | Custom Wayfire plugins: `layer-slide` (slide/fade for layer surfaces by namespace, genie minimize, `unlock-options` IPC), `swipe-gestures`. Built `.so` files live in `~/.local/lib/wayfire/` with versioned names. |
| `wayfire/edp-toggle`, `cube-goto` | Super+F7 internal panel toggle; cube rotate to workspace N. |
| `quickshell-flat/` | The flat profile's shell (bottom panel + sidebar). Has its own detailed `CLAUDE.md` — read it before editing. |
| `quickshell/`, `hypr/` | Hyprland's shell and config (`hyprland.lua`, hyprlock, hypridle). `hypr/hypridle-wayfire.conf` + `hypr/scripts/idle-wayfire.sh` are the Wayfire copies. |

Wayfire gotchas:
- The `wayfire/set-config-options` IPC **locks** the options it sets: later `wayfire.ini` edits to them are ignored until Wayfire restarts. Don't use it for temporary tests; release with `layer-slide/unlock-options`.
- Only one hypridle may run: `systemd/user/hypridle.service.d/not-wayfire.conf` keeps the systemd one out of Wayfire (Wayfire autostarts its own).
- `preserve-output` must stay in `[core] plugins` (keeps window placement across suspend).
- Wayfire hides the whole Top layer under a fullscreen window — anything that should stay visible or animate there needs the Overlay layer.

## Look-alike configs (follow the quickshell-flat panel style)

Flat `surface0` "pills" with a colored underline/edge, Mocha palette, the live accent:
- `tmux/flat.conf` (theme, sourced from `~/.tmux.conf`, which holds the keybinds) + `tmux/accent.sh` (re-run on client focus/attach; also sets the thumbs hint color). `tmux/keys.sh` is the `prefix ?` fuzzy keybind picker (Enter replays the key with `send-keys -K`). Plugins via TPM in `~/.tmux/plugins/` (not tracked): vim-tmux-navigator, resurrect, yank, sessionx, thumbs, open, extrakto. **tmux-thumbs carries a local patch** (`src/view.rs`: dim overlay0 backdrop) and is built with `cargo build --release --target-dir=target` in its folder.
- `~/.claude/statusline.sh` — Claude Code statusline.
- `kitty/` — `mocha.conf` colors, `background_opacity 0.9`; `wayfire-profile.py` (via `geninclude`) adds flat-profile-only padding.
- Also themed: `mako`, `wofi`, `wlogout`, `btop`, `cava`, `yazi`, `zathura`, `fastfetch`, `starship*.toml`, `gtk-3.0/4.0`, `nvim`.

## Dotfiles repo

Bare repo at `~/.dotfiles` with the work tree at `~` (remote `git@github.com:schultzh06/dotfiles.git`), used through the zsh alias `dotfiles` (`git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME`). `~/README.md` describes the setup for the repo — keep it in sync when adding major pieces. The user commits and pushes themselves — don't commit to it unless asked. Don't create nested git repos inside tracked folders (e.g. as a pre-refactor snapshot): `dotfiles add` would then store a broken pointer instead of the files.
