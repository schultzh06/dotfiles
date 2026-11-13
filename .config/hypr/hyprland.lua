-- schultzh06

require("animations")

hl.bind("PRINT", hl.dsp.exec_cmd([[grim -g "$(slurp)" - | wl-copy]]))
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd([[grim - | wl-copy]]))

------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/

hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@239.76", position = "0x0", scale = 1 })

-- Desktop layout, mirrors wayfire.ini [output:DP-*]: DP-2 portrait (transform 1 = 90°)
-- to the right of DP-1, DP-1 offset down 185px so the two are vertically centered.
hl.monitor({ output = "DP-1", mode = "1920x1080@239.76", position = "0x185", scale = 1, vrr = 1 })
hl.monitor({ output = "DP-2", mode = "1920x1080@144", position = "1920x0", scale = 1, transform = 1, vrr = 1 })

---------------------
---- MY PROGRAMS ----
---------------------

local terminal = "kitty"
local menu     = "pkill wofi || wofi --show drun"


-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    local fetchMonitor = hl.get_monitor("DP-2") and "DP-2" or "eDP-1"
    hl.exec_cmd(
        terminal ..
        [[ --class fastfetch-float --directory ~ -o remember_window_size=no -o initial_window_width=105c -o initial_window_height=32c -e sh -c 'fastfetch; exec zsh']],
        { monitor = fetchMonitor })
    hl.exec_cmd("gnome-keyring-daemon --start --components=pkcs11,secrets,ssh")
    hl.exec_cmd("qs")
    hl.exec_cmd("clipse -listen") -- clipboard history daemon (SUPER+SHIFT+V opens it)
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("EDITOR", "nvim")
hl.env("VISUAL", "nvim")


-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Blends a hex color toward white by `amount` (0-1) -- used to make the
-- border a bit lighter than the raw accent, same treatment as the
-- Bibata-Modern-Rosewater cursor (also blended 40% toward white).
local function lighten_hex(hex, amount)
    local r = tonumber(hex:sub(1, 2), 16)
    local g = tonumber(hex:sub(3, 4), 16)
    local b = tonumber(hex:sub(5, 6), 16)
    r = math.floor(r + (255 - r) * amount)
    g = math.floor(g + (255 - g) * amount)
    b = math.floor(b + (255 - b) * amount)
    return string.format("%02x%02x%02x", r, g, b)
end

-- Accent follows the shared Mocha-name file (also read live by both
-- Quickshell configs and tmux). Hyprland only re-reads it on reload, so after
-- `wf-profile accent X` run `hyprctl reload` to recolor the borders.
local mocha = {
    rosewater = "f5e0dc", flamingo = "f2cdcd", pink = "f5c2e7", mauve = "cba6f7",
    red = "f38ba8", maroon = "eba0ac", peach = "fab387", yellow = "f9e2af",
    green = "a6e3a1", teal = "94e2d5", sky = "89dceb", sapphire = "74c7ec",
    blue = "89b4fa", lavender = "b4befe",
}
local function read_accent()
    local f = io.open(os.getenv("HOME") .. "/.config/wayfire/profiles/accent", "r")
    if not f then return mocha.pink end
    local name = (f:read("*l") or ""):gsub("%s", "")
    f:close()
    return mocha[name] or mocha.pink
end
local accentHex = read_accent()
local borderHex = lighten_hex(accentHex, 0.4)

-- Refer to https://wiki.hypr.land/Configuring/Basics/Variables/
hl.config({
    general = {
        gaps_in          = 2,
        gaps_out         = 10,

        border_size      = 2,

        col              = {
            active_border   = { colors = { "rgba(" .. borderHex .. "4d)", "rgba(" .. borderHex .. "aa)", "rgba(" .. borderHex .. "4d)" }, angle = 45 },
            inactive_border = "rgba(" .. borderHex .. "4d)",
        },

        -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
        resize_on_border = false,

        -- Please see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Tearing/ before you turn this on
        allow_tearing    = false,

        layout           = "scrolling",
    },

    decoration = {
        rounding       = 5,
        rounding_power = 2,

        -- Change transparency of focused and unfocused windows
        active_opacity = 1.0,

        dim_inactive   = true,
        dim_strength   = 0.06,

        shadow         = {
            enabled      = true, -- macOS glass reads flat without a soft shadow under it
            range        = 5,
            render_power = 3,
            color        = 0x99000000, -- softer/more transparent than 0xee, tighter alpha falloff
        },

        blur           = {
            enabled           = true,
            size              = 2,     -- 3 is too thin to read as "frosted", 8-10 is the macOS range
            passes            = 2,     -- more passes = smoother gradient falloff, this is the biggest lever
            noise             = 0.015, -- macOS glass isn't perfectly smooth; adds the grain
            contrast          = 1.2,
            brightness        = .96,   -- keeps it from blowing out over light wallpapers/windows
            vibrancy          = 0.25,  -- your 0.1696 is too subtle, macOS saturates what's behind it more
            vibrancy_darkness = 0.1,
            special           = true,
            popups            = false, -- right-click menus etc.; see no-blur-windows below
            new_optimizations = true,
            -- Without this, a blurred floating window sitting over another
            -- blurred window has to blur an already-blurred result -- the
            -- cost compounds with every blurred layer stacked underneath.
            -- xray makes every blur sample straight from the clean
            -- desktop/wallpaper behind everything instead, so stacked
            -- blurred windows cost the same as just one.
            xray              = true,
        },

    },

    animations = {
        enabled = true,
    },
})

-- See https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/ for more
hl.config({
    scrolling = {
        fullscreen_on_one_column = true,
        column_width             = 0.5,
        wrap_focus               = false,
    },
})

----------------
----  MISC  ----
----------------

hl.config({
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "rgb(1e1e2e)",
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        numlock_by_default = true,
        kb_layout          = "us",
        kb_variant         = "",
        kb_model           = "",
        kb_options         = "",
        kb_rules           = "",

        follow_mouse       = 1,

        sensitivity        = 0, -- -1.0 - 1.0, 0 means no modification.

        touchpad           = {
            natural_scroll = false,
            scroll_factor = 0.5
        },
    },
})

-- Touchpad: 3-finger swipes are bound further down (after focus_column)
-- as discrete focus/workspace steps. 4-finger up/down opens the expo
-- overview; volume lives on 4-finger left/right.

hl.gesture({
    fingers = 4,
    direction = "up",
    action = function()
        hl.exec_cmd("quickshell ipc call expo toggle")
    end
})

hl.gesture({
    fingers = 4,
    direction = "down",
    action = function()
        hl.exec_cmd("quickshell ipc call expo toggle")
    end
})

hl.gesture({
    fingers = 4,
    direction = "right",
    action = function() hl.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+") end,
})

hl.gesture({
    fingers = 4,
    direction = "left",
    action = function() hl.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-") end,
})


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"

local edp_disabled = false

local function set_edp(disabled)
    edp_disabled = disabled
    hl.monitor({ output = "eDP-1", disabled = disabled })
end

hl.bind("SUPER + F7", function()
    set_edp(not edp_disabled)
end, { locked = true })

hl.bind("switch:on:Lid Switch", function() set_edp(true) end, { locked = true })
hl.bind("switch:off:Lid Switch", function() set_edp(false) end, { locked = true })

-- See https://wiki.hypr.land/Configuring/Basics/Binds/
hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + SHIFT + Q",
    hl.dsp.exec_cmd(terminal ..
        " --class kitty-float -o remember_window_size=no -o initial_window_width=105c -o initial_window_height=32c"))
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind(mainMod .. " + M",
    hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("pkill wlogout || wlogout"))
hl.bind(mainMod .. " + E",
    hl.dsp.exec_cmd(terminal ..
        " --class yazi-float -o remember_window_size=no -o initial_window_width=105c -o initial_window_height=32c -e yazi"))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + SHIFT + V",
    hl.dsp.exec_cmd(terminal ..
        " --class clipse-float -o remember_window_size=no -o initial_window_width=80c -o initial_window_height=28c -e clipse"))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("overskride"))
hl.bind(mainMod .. " + Space", hl.dsp.exec_cmd("quickshell ipc call expo toggle"))

-- Hold-Super navigation hints (quickshell SuperHints.qml): pressing and
-- releasing Super emits socket2 custom events the shell listens for.
-- non_consuming so apps and every other Super combo still see Super;
-- ignore_mods so the release matches regardless of the mod state at
-- release time; transparent because any consuming Super+X bind firing in
-- between "shadows" every bind on a still-held key (KeybindManager's
-- shadowKeybinds) -- Super_L included -- which silently swallowed the
-- release after e.g. Super+H. Transparent binds can't be shadowed.
for _, superKey in ipairs({ "Super_L", "Super_R" }) do
    local opts = { ignore_mods = true, non_consuming = true, transparent = true }
    hl.bind(superKey, hl.dsp.event("superhint>>down"), opts)
    hl.bind(superKey, hl.dsp.event("superhint>>up"),
        { ignore_mods = true, non_consuming = true, transparent = true, release = true })
end
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("pkill -x qs; qs"))

hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("systemctl suspend"))

hl.bind("XF86PowerOff", hl.dsp.exec_cmd("pkill wlogout || wlogout"))

hl.bind(mainMod .. " + PRINT",
    hl.dsp.exec_cmd('grim -g "$(slurp)" ~/Pictures/screenshots/$(date +%Y-%m-%d_%H-%M-%S).png'))

-- Move focus with mainMod + vim keys

-- Left/right walk the scrolling tape's columns in order via the layout's
-- own "focus l/r" -- plain hl.dsp.focus({ direction }) picks the nearest
-- window by on-screen geometry, which ignores off-screen columns and so
-- ping-pongs between neighbours or jumps monitors early. Only once the
-- layout can't move (last column, or a floating/non-scrolling window is
-- focused) does it fall back to the geometric focus, which then crosses
-- to the adjacent monitor.
local function focus_column(dir)
    return function()
        local before = hl.get_active_window()
        hl.dispatch(hl.dsp.layout("focus " .. dir:sub(1, 1)))
        local after = hl.get_active_window()
        if not before or not after or before.address == after.address then
            hl.dispatch(hl.dsp.focus({ direction = dir }))
        end
    end
end

for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
    if dir == "left" or dir == "right" then
        hl.bind(mainMod .. " + " .. key, focus_column(dir))
    else
        hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ direction = dir }))
    end
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.swap({ direction = dir }))
    hl.bind(mainMod .. " + CTRL + " .. key, hl.dsp.window.move({ direction = dir }))
end

-- Switch workspaces with mainMod + [0-9]
-- Move active window to a workspace with mainMod + SHIFT + [0-9]
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- Step to the next (dir = 1) / previous (dir = -1) workspace on the
-- focused monitor by ID, without wrapping. Past the last one it lands on
-- the next free ID (one no monitor is using), creating it here; before the
-- first it falls back to the closest free ID below, or stays put at 1.
local function step_workspace(dir)
    return function()
        local mon = hl.get_active_monitor()
        local cur = hl.get_active_workspace()
        if not mon or not cur then return end

        local used, target = {}, nil
        for _, ws in ipairs(hl.get_workspaces()) do
            if not ws.special and ws.id > 0 then
                used[ws.id] = true
                local d = (ws.id - cur.id) * dir
                if d > 0 and ws.monitor and ws.monitor.id == mon.id
                    and (not target or d < (target - cur.id) * dir) then
                    target = ws.id
                end
            end
        end

        if not target then
            local id = cur.id + dir
            while id >= 1 and used[id] do id = id + dir end
            if id >= 1 then target = id end
        end

        if target then hl.dispatch(hl.dsp.focus({ workspace = target })) end
    end
end

hl.bind(mainMod .. " + Tab", step_workspace(1))
hl.bind(mainMod .. " + SHIFT + Tab", step_workspace(-1))

-- 3-finger swipes follow the fingers: left/right moves column focus the
-- same way as mainMod + h/l, up = previous workspace (mainMod + SHIFT + Tab),
-- down = next workspace (mainMod + Tab). Each is registered twice, bare and
-- with mainMod held, since gestures only fire on an exact modifier match --
-- holding Super while swiping keeps the SuperHints overlay up.
for dir, action in pairs({
    left = focus_column("left"),
    right = focus_column("right"),
    up = step_workspace(-1),
    down = step_workspace(1),
}) do
    hl.gesture({ fingers = 3, direction = dir, action = action })
    hl.gesture({ fingers = 3, direction = dir, mods = mainMod, action = action })
end
hl.bind(mainMod .. " + grave", hl.dsp.focus({ workspace = "previous" }))

hl.bind(mainMod .. " + comma", hl.dsp.focus({ monitor = "-1" }))
hl.bind(mainMod .. " + period", hl.dsp.focus({ monitor = "+1" }))
hl.bind(mainMod .. " + SHIFT + comma", hl.dsp.workspace.move({ monitor = "-1" }))
hl.bind(mainMod .. " + SHIFT + period", hl.dsp.workspace.move({ monitor = "+1" }))

hl.bind(mainMod .. " + F", hl.dsp.layout("center")) -- center focused column

-- Scrolling layout (niri-style column controls)
-- See https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
hl.bind(mainMod .. " + W", hl.dsp.layout("colresize +conf")) -- cycle preset widths (1/3, 1/2, 2/3, full)
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.layout("colresize -conf"))

-- Maximize-column toggle that also undoes the layout's side effect: when a
-- window sharing a column (stacked via mainMod+[ / ]) gets maximized, the
-- scrolling layout expels it into its own new column right after the old
-- one, and un-maximizing only restores the width. So remember where it sat
-- and, on the way back, consume it into the previous column and swap it up
-- to its old slot. Skipped if the tape changed shape in between.
local maximizeHome = {} -- window address -> { col, slot } (0-based)
local function toggle_column_maximize()
    local w = hl.get_active_window()
    if not w then return end
    local layout = type(w.layout) == "table" and w.layout or nil

    if w.fullscreen == 0 then
        if layout and layout.column and #layout.column.windows > 1 then
            maximizeHome[w.address] = { col = layout.column.index, slot = layout.index_in_column }
        else
            maximizeHome[w.address] = nil
        end
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
        return
    end

    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
    local home = maximizeHome[w.address]
    maximizeHome[w.address] = nil
    if not home then return end

    local now = hl.get_active_window()
    local l = now and type(now.layout) == "table" and now.layout or nil
    if not (l and l.column and now.address == w.address
            and l.column.index == home.col + 1 and #l.column.windows == 1) then
        return
    end
    hl.dispatch(hl.dsp.layout("consume_or_expel prev"))
    for _ = 1, 16 do
        local cur = hl.get_active_window()
        local cl = cur and type(cur.layout) == "table" and cur.layout or nil
        if not cl or cl.index_in_column <= home.slot then break end
        hl.dispatch(hl.dsp.window.swap({ direction = "up" }))
    end
end

hl.bind(mainMod .. " + SHIFT + F", toggle_column_maximize)                         -- maximize column (toggle)
hl.bind(mainMod .. " + CTRL + F", hl.dsp.window.fullscreen({ action = "toggle" })) -- real fullscreen
hl.bind(mainMod .. " + bracketleft", hl.dsp.layout("consume_or_expel prev"))       -- pull into / push out of prev column
hl.bind(mainMod .. " + bracketright", hl.dsp.layout("consume_or_expel next"))      -- same, next column
hl.bind(mainMod .. " + Home", hl.dsp.layout("fit tobeg"))                          -- jump to first column
hl.bind(mainMod .. " + End", hl.dsp.layout("fit toend"))                           -- jump to last column
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.window.pin())                            -- floating, all workspaces
hl.bind(mainMod .. " + ALT + Tab", function()                                      -- floating-friendly cycle
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.bring_to_top())
end)

-- Scratchpad
hl.bind(mainMod .. " + Z", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + Z", hl.dsp.window.move({ workspace = "special:magic" }))

-- Niri-style wheel: mainMod + scroll walks the columns of the scrolling
-- tape, mainMod + SHIFT + scroll walks this monitor's workspaces ("m" prefix).
hl.bind(mainMod .. " + mouse_down", hl.dsp.layout("focus r"))
hl.bind(mainMod .. " + mouse_up", hl.dsp.layout("focus l"))
hl.bind(mainMod .. " + SHIFT + mouse_down", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + SHIFT + mouse_up", hl.dsp.focus({ workspace = "m-1" }))

-- Mouse side buttons (mouse:275 = back, mouse:276 = forward) move focus
-- left/right, which in the scrolling layout also scrolls the tape.
hl.bind(mainMod .. " + mouse:275", focus_column("left"))
hl.bind(mainMod .. " + mouse:276", focus_column("right"))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind(mainMod .. " + ALT + mouse:272", hl.dsp.window.resize(), { mouse = true })

-- Laptop multimedia keys for volume and LCD brightness
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
    { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
    { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
    { locked = true, repeating = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
    { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"), { locked = true, repeating = true })

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })


--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- and https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/

hl.window_rule({
    -- Ignore maximize requests from all apps. You'll probably like this.
    name           = "suppress-maximize-events",
    match          = { class = ".*" },

    suppress_event = "maximize",
})

hl.window_rule({
    -- Fix some dragging issues with XWayland
    name     = "fix-xwayland-drags",
    match    = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

-- Blur is kept for layer surfaces (bar/dock, mako, wofi, hints) and the
-- special workspace (its backdrop via blur.special, plus the windows on it).
-- Regular windows skip it: with kitty at 0.45 opacity and inactive windows
-- at 0.9, every tiled window was paying for a blur pass each frame.
hl.window_rule({
    name    = "no-blur-windows",
    match   = { workspace = "s[false]" },
    no_blur = true,
})

-- Blur for layer-shell surfaces (decoration.blur only covers windows by default)
hl.layer_rule({ name = "blur-quickshell", match = { namespace = "quickshell" }, blur = true, ignore_alpha = 0.15 })
hl.layer_rule({ name = "blur-mako", match = { namespace = "notifications" }, blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "blur-wofi", match = { namespace = "wofi" }, blur = true })
-- Hold-Super hints animate themselves in quickshell (fade + arrows sliding
-- out from each screen edge); the global "layers" slide would move the
-- whole full-screen surface as one block on top of that.
-- Blurred behind the (semi-transparent) pills only: ignore_alpha skips the
-- fully transparent rest of the full-screen surface. xray off so the pills
-- frost the window actually behind them rather than the wallpaper (global
-- xray = true above) -- pricier, but this layer is only up while Super is held.
hl.layer_rule({
    name         = "superhints",
    match        = { namespace = "^quickshell-hints$" },
    no_anim      = true,
    blur         = true,
    ignore_alpha = 0.2,
    xray         = false,
})

-- Hyprland-run windowrule
hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },

    move  = "20 monitor_h-120",
    float = true,
})

-- Floating windows

local floaters = {
    "^(imv)$",
    "^(mpv)$",
    "^(kitty-float)$",
    "^(yazi-float)$",
    "^(clipse-float)$",
    "^(org.pulseaudio.pavucontrol)$",
    "^(nm-connection-editor)$",
    "^(blueman-manager)$",
    "^(io\\.github\\.kaii_lb\\.Overskride)$",
    "^(org\\.kde\\.polkit-kde-authentication-agent-1)$",
}

for _, c in ipairs(floaters) do
    hl.window_rule({
        match = { class = c },
        float = true,
        center = true,
    })
end

-- Startup fastfetch terminal: floats, centered, sized in the exec_cmd call
-- above (kitty's own cell-based -o override, not a pixel/percent window
-- rule), and tucked into the existing special:magic scratchpad (see
-- mainMod+Z) rather than landing on ws1 -- "silent" moves it there
-- without switching your active workspace to follow it.
hl.window_rule({
    name      = "fastfetch-startup",
    match     = { class = "^(fastfetch-float)$" },

    float     = true,
    center    = true,
    workspace = "special:magic silent",
})

-- Bitwarden's Brave popup (its extension ID: nngceckbapebfimnlniiiahkandclblb)
-- opens as its own app-style window for sign-in/unlock. Without this it
-- tiles like a normal Brave window instead of floating like a real popup.
hl.window_rule({
    name   = "float-bitwarden-popup",
    match  = { class = "^(brave-nngceckbapebfimnlniiiahkandclblb(__popup_index\\.html)?-Default)$" },

    float  = true,
    center = true,
    size   = "520 650",
})

-- Discord (official client + common alt clients)
hl.window_rule({
    name  = "float-discord",
    match = { class = "^(discord|vesktop|equibop|WebCord)$" },
    float = true,
})

-- Steam friends list only (not the main library window)
hl.window_rule({
    name  = "float-steam-friends",
    match = { class = "^steam$", title = "^Friends List$" },
    float = true,
})
