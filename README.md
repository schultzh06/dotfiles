# dotfiles

Personal dotfiles for an Arch Linux desktop (Ryzen 9 9900X, RX 9070 XT; a
1080p 240 Hz main monitor plus a 1080p 144 Hz one in portrait) running **Wayfire** with a hand-built [Quickshell](https://quickshell.org)
panel and sidebar. Everything is styled in Catppuccin Mocha with one switchable
accent color that the whole desktop follows live. Hyprland is still set up as a
fallback session.

> **Branches:** `main` is the desktop. The setup started on a laptop (Lenovo
> Slim Pro 7, Radeon 680M + RTX 3050); that version lives on the `laptop`
> branch. A few laptop bits are still on `main` and do nothing here (the
> internal-panel toggle, brightness / keyboard-backlight sliders that hide
> without a backlight device, battery idle timings).

Tracked with a [bare git repo](https://www.atlassian.com/git/tutorials/dotfiles)
rooted at `~` — see **Install** below.

## What's here

### Wayfire (daily driver)

| Path | Purpose |
| --- | --- |
| `.config/wayfire.ini` | Wayfire config: plugins, keybinds, outputs, autostart. Live-reloads on save |
| `.config/wayfire/wf-profile` | Profile + accent switcher: `wf-profile flat`, `wf-profile accent <mocha color>`, `wf-profile restart-shell` |
| `.config/wayfire/profiles/` | `flat.ini` (keys written into `wayfire.ini`, `@accent@` filled in), the current `accent`, and `templates/` that render accent-colored wofi/wlogout styles |
| `.config/wayfire/plugins/` | Custom C++ Wayfire plugins: `layer-slide` (slide/fade animations for layer-shell surfaces, genie minimize), `swipe-gestures`, `round-corners` (rounded window corners) and `pixdecor-patch` (patched build of the pixdecor decorator) |
| `.config/wayfire/ws-cycle` | (currently unbound; was `SUPER + Tab`) next/previous workspace through the 3×3 grid in reading order, wrapping around |
| `.config/wayfire/grab-stranded` | Moves windows left on an unplugged monitor onto the focused one |
| `.config/wayfire/xwayland-cursor` | Gives XWayland a themed root cursor (X clients without their own cursor otherwise show the built-in X) |
| `.config/wayfire/edp-toggle`, `cube-goto` | Laptop leftovers, unbound: internal panel toggle; rotate the cube to workspace N |
| `.config/wayfire/power-menu` | Opens wlogout with its buttons on the focused monitor (2×3 grid on the portrait screen) and `wlogout/layout-flat`, whose Suspend goes through `quickshell-flat/scripts/suspend.sh` (lock fully drawn before sleeping) |
| `.config/quickshell-flat/` | The shell: bottom panel (now playing, quick toggles, taskbar, stats, tray, clock), a slide-out sidebar (media, toggles, sliders, system graphs, apps, notifications, power), its own notification daemon (popups + history in the sidebar, do not disturb), a volume OSD, a lock screen (hypridle's Wayfire lock_cmd; hyprlock is the fallback), and an animated, music-reactive shader wallpaper (`shaders/`). See its `CLAUDE.md` for architecture notes |

### Hyprland (fallback)

| Path | Purpose |
| --- | --- |
| `.config/hypr/` | Hyprland config (native Lua via `hyprland.lua`), animations, hyprlock, hypridle (+ the Wayfire copies `hypridle-wayfire.conf` / `scripts/idle-wayfire.sh`) |
| `.config/quickshell/` | Hyprland's Quickshell bar, dock and Mission Control-style workspace overview |

### Everything else

| Path | Purpose |
| --- | --- |
| `.config/kitty/` | Terminal (Mocha colors, 0.9 opacity; `wayfire-profile.py` adds flat-profile padding) |
| `.tmux.conf`, `.config/tmux/` | tmux keybinds; `flat.conf` theme matching the panel, `accent.sh` follows the accent |
| `.claude/statusline.sh` | Claude Code status line in the same pill style |
| `.config/mako/`, `.config/wofi/`, `.config/wlogout/` | Notifications (Hyprland only; Wayfire uses quickshell-flat's), launcher, power menu (the `flat` variants are generated from the templates; `wlogout/layout-flat` is hand-written, Wayfire only) |
| `.config/nvim/` | Neovim (native `vim.pack`, no plugin manager) |
| `.config/yazi/`, `.config/btop/`, `.config/cava/`, `.config/zathura/`, `.config/fastfetch/` | File manager, system monitor, audio visualizer, PDF viewer, fetch |
| `.config/starship*.toml` | Shell prompt: `starship-flat.toml` (default; generated from `wayfire/profiles/templates/`, follows the accent), classic powerline `starship.toml`/`-compact` (`STARSHIP_STYLE=classic`), `-tty` for the console |
| `.config/refind/` | rEFInd boot menu: Catppuccin overview background, lavender accent, no timeout; Windows (firmware BootNext, for BitLocker TPM), Arch, Firmware setup (`fwsetup/`). `sudo ./install.sh` puts it on the ESP; systemd-boot stays as fallback |
| `.config/systemd/user/` | User units: hypridle kept out of Wayfire (it runs its own), restic backup failure alerts (alerts currently disabled; the system `restic-backup.timer` runs daily to B2) |
| `.config/CLAUDE.md` | Notes on how the whole setup fits together, for Claude Code |
| `.zshrc`, `.bashrc`, `.zprofile`, `.bash_profile`, `.vimrc`, `.gitconfig` | Shell/tooling config |

Deliberately **not** tracked: anything under `.ssh/`, `.gnupg/`, browser
profiles, app auth/session state, caches, or generated plugin installs (e.g.
`nvim`'s plugin dir, `pnpm`/`npm`/`cargo` caches, built Wayfire plugin `.so`s
in `~/.local/lib/wayfire/`).

## Notable custom bits

- **One live accent.** `wf-profile accent mauve` recolors the panel, window
  borders, notifications, wofi/wlogout, tmux, and the Claude Code status line without
  restarting anything.
- **Flat panel + sidebar** (`SUPER + A`): the sidebar slides in from the left
  with media controls, quick toggles (VPN / Tailscale exit node, power profile,
  idle, Bluetooth), brightness/volume sliders, system graphs and notifications.
- **Fullscreen-aware panel**: slides off-screen when a fullscreen window is on
  the current workspace, and back up when you leave it or open the sidebar.
- **`layer-slide` plugin**: slide/fade animations for the sidebar, OSDs
  and launcher, plus a genie minimize effect aimed at the taskbar icon.
- **3×3 workspace grid** per monitor: `SUPER + 1-9` jumps straight to one,
  `SUPER + Tab` steps through them, `SUPER + J/K` moves between rows, and
  `SUPER + H/L` switches monitors. In expo (`SUPER + Space`), `1-9` picks a
  workspace. The cube is still there behind `CTRL + SUPER + drag`.
- **Lock-then-suspend** on `SUPER + SHIFT + S` and idle: the lock screen is
  fully drawn before the machine sleeps, so the desktop never flashes on wake.

## Keybinds (Wayfire)

| Keys | Action |
| --- | --- |
| `SUPER + Q` / `SUPER + Enter` | Terminal (`SHIFT` for a floating one) |
| `SUPER + R` | Launcher |
| `SUPER + A` | Sidebar |
| `SUPER + E` | Files (yazi) |
| `SUPER + SHIFT + V` | Clipboard history (clipse) |
| `SUPER + Space` / `SUPER + W` | Expo / scale overview |
| `SUPER + 1-9` / `SUPER + SHIFT + 1-9` | Go to workspace / take the focused window there |
| `SUPER + Tab` / `SUPER + SHIFT + Tab` | Next / previous workspace |
| `SUPER + J/K` | Workspace row down / up |
| `SUPER + H/L` | Monitor left / right (`SUPER + O` or `.` / `,` next / previous; add `SHIFT` to take the window) |
| `ALT + Tab` / `ALT + Esc` | Window switcher / instant window cycle |
| `SUPER + SHIFT + F` | Fullscreen |
| `SUPER + Esc` | Power menu |
| `SUPER + SHIFT + S` | Lock and suspend |
| `SUPER + SHIFT + R` | Restart Quickshell |
| `SUPER + SHIFT + G` | Grab windows left on an unplugged monitor onto this one |
| `Print` / `SHIFT + Print` / `SUPER + Print` | Screenshot area / full to clipboard, area to `~/Pictures/screenshots` |

tmux uses the default `C-b` prefix, with windows numbered from 1:

| Keys | Action |
| --- | --- |
| `prefix ?` | Fuzzy-search every binding; Enter runs it |
| `prefix h/j/k/l`, `prefix H/J/K/L` | Move between / resize panes |
| `Ctrl + h/j/k/l` | Move across tmux panes and nvim splits (vim-tmux-navigator) |
| `prefix b` / `prefix 0` | Last window / window 10 |
| `prefix F` | Cycle layouts |
| `prefix [` | Copy mode with vim keys (`v`/`V`/`Ctrl+v` select, `y` copies to the clipboard) |
| `prefix Space` | tmux-thumbs: hint letters on paths, hashes, URLs, IPs… (lowercase copies, uppercase pastes) |
| `prefix e` | extrakto: fzf over the scrollback's words, paths and URLs |
| `prefix O` | tmux-sessionx session picker |
| `prefix Ctrl+s` / `Ctrl+r` | Save / restore sessions (tmux-resurrect) |
| `prefix r` | Reload `~/.tmux.conf` |

Plugins are managed with [TPM](https://github.com/tmux-plugins/tpm): clone it
to `~/.tmux/plugins/tpm`, then `prefix I`. tmux-thumbs needs Rust to build
(`cargo build --release --target-dir=target` in its folder); this setup also
patches its `src/view.rs` to draw a dimmed backdrop (see the comment in
`.tmux.conf`).

## Install

Packages these configs use (all installed on the source machine):

- **Desktop**: `wayfire`, `wayfire-plugins-extra`, `quickshell`,
  `mako` (Hyprland), `wofi`, `wlogout`, `hyprlock`, `hypridle`, `wlopm`
- **Hyprland fallback**: `hyprland`, `hyprpaper`
- **Login**: `greetd`, `greetd-tuigreet`, `uwsm`
- **Apps/CLI**: `kitty`, `tmux`, `neovim`, `yazi`, `zathura`, `btop`, `cava`,
  `fastfetch`, `starship`, `zoxide`, `fzf`, `eza`, `bat`, `jq`, `overskride`, `rust` (tmux-thumbs),
  `clipse-wayland-bin` (AUR)
- **Wayland utils**: `grim`, `slurp`, `wl-clipboard`, `wtype`, `playerctl`,
  `brightnessctl`, `wireplumber`, `pipewire-pulse`
- **Network/backup**: `tailscale`, `wireguard-tools`, `restic`
- **Fonts/themes**: `ttf-jetbrains-mono-nerd`, `ttf-nerd-fonts-symbols`,
  `inter-font`, `papirus-icon-theme`, `bibata-cursor-theme-bin` (AUR)

```bash
git clone --bare <this-repo-url> "$HOME/.dotfiles"
alias dotfiles='git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME'

# back up anything that would conflict, then:
dotfiles checkout

dotfiles config --local status.showUntrackedFiles no
```

Add the `dotfiles` alias to your shell rc (`.zshrc`/`.bashrc`) to keep using
it after this session. The custom Wayfire plugins build with meson (see each
plugin's README) and are loaded from `~/.local/lib/wayfire/`.

## License

MIT — see [LICENSE](LICENSE). Note the vendored yazi flavor under
`.config/yazi/flavors/catppuccin-mocha.yazi/` carries its own license from
upstream, and `genie.hpp` in the `layer-slide` plugin is MIT © Scott Moreau.
