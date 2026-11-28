pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Catppuccin Mocha, plus the animation
// constants shared across every bar module.
QtObject {
    id: root

    readonly property color base: "#1e1e2e"
    readonly property color mantle: "#181825"
    readonly property color crust: "#11111b"
    readonly property color surface0: "#313244"
    readonly property color surface1: "#45475a"
    readonly property color surface2: "#585b70"
    readonly property color overlay0: "#6c7086"
    readonly property color overlay1: "#7f849c"
    readonly property color overlay2: "#9399b2"
    readonly property color subtext0: "#a6adc8"
    readonly property color subtext1: "#bac2de"
    readonly property color text: "#cdd6f4"
    readonly property color lavender: "#b4befe"
    readonly property color blue: "#89b4fa"
    readonly property color teal: "#94e2d5"
    readonly property color green: "#a6e3a1"
    readonly property color yellow: "#f9e2af"
    readonly property color peach: "#fab387"
    readonly property color red: "#f38ba8"
    readonly property color mauve: "#cba6f7"
    readonly property color rosewater: "#f5e0dc"

    readonly property color pink: "#f5c2e7"
    readonly property color flamingo: "#f2cdcd"
    readonly property color maroon: "#eba0ac"
    readonly property color sky: "#89dceb"
    readonly property color sapphire: "#74c7ec"

    // Single accent used throughout the shell, picked by name (any
    // Catppuccin color above) in ~/.config/wayfire/profiles/accent -- the
    // same file wf-profile uses for window borders etc. Watched live, so
    // `wf-profile accent mauve` recolors without a restart. The Behavior
    // means every binding using Theme.accent animates on change.
    property string accentName: "pink"
    readonly property var palette: ({
        rosewater: rosewater, flamingo: flamingo, pink: pink, mauve: mauve,
        red: red, maroon: maroon, peach: peach, yellow: yellow, green: green,
        teal: teal, sky: sky, sapphire: sapphire, blue: blue, lavender: lavender
    })
    property color accent: palette[accentName] || pink
    property FileView accentFile: FileView {
        path: Quickshell.env("HOME") + "/.config/wayfire/profiles/accent"
        preload: true
        watchChanges: true
        onFileChanged: reload()
    }
    // textChanged fires on the first load and on every reload after the
    // file changes (`loaded` only flips once; see DockPins.qml).
    property Connections accentFileWatcher: Connections {
        target: root.accentFile
        function onTextChanged() {
            var name = root.accentFile.text().trim();
            if (name in root.palette) root.accentName = name;
        }
    }
    Behavior on accent {
        ColorAnimation { duration: animSlow; easing.type: easeOutCubic }
    }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // Blend two colors linearly, t in [0,1].
    function mix(c1, c2, t) {
        return Qt.rgba(
            c1.r + (c2.r - c1.r) * t,
            c1.g + (c2.g - c1.g) * t,
            c1.b + (c2.b - c1.b) * t,
            c1.a + (c2.a - c1.a) * t
        );
    }

    // Desktop-only eye candy (the laptop shares these dotfiles but stays
    // minimal): true on the desktop, arch-matx.
    property FileView hostnameFile: FileView { path: "/etc/hostname"; blockLoading: true }
    readonly property bool isDesktop: hostnameFile.text().trim() === "arch-matx"

    // Animated shader wallpaper (modules/Wallpaper.qml); desktop only.
    readonly property bool shaderWallpaper: isDesktop
    // Wallpaper redraw rate. The motion is slow, so 60 looks as smooth as
    // the monitor's 240 at a quarter of the compositor repaints.
    readonly property int wallpaperFps: 60

    readonly property string fontFamily: "Inter"
    readonly property string iconFontFamily: "Symbols Nerd Font"

    // App launcher grid (LauncherState, modules/Launcher.qml): columns x
    // visible rows of cells, each a big icon with the name below.
    readonly property int launcherColumns: 6
    readonly property int launcherRows: 4
    readonly property int launcherCellWidth: 112
    readonly property int launcherCellHeight: 108
    readonly property int launcherIconSize: 48


    // Bottom panel (Panel.qml): full-width, slightly translucent. Pills sit inside it with
    // a thin accent underline; tooltips and menus open upwards.
    readonly property int panelHeight: 44
    // Panel and sidebar background opacity (mantle); the wallpaper shows through.
    readonly property real panelOpacity: 0.65
    // Portrait screens get no blur (see isPortrait), so less see-through.
    readonly property real panelOpacityUnblurred: 0.9
    // Panel background stripes (modules/PanelStripes.qml), the boot
    // background's diagonal look (~/.config/refind): [left block, centre,
    // right block], the outer blocks mirrored and sized to the wider side
    // group plus panelStripePad; the slope is the boot background's
    // (horizontal drift per unit of height: 200px over 603px).
    readonly property var panelStripes: [base, mantle, crust]
    readonly property real panelStripeSlope: 200 / 603
    readonly property int panelStripePad: 24
    function panelOpacityFor(screen) {
        return isPortrait(screen) ? panelOpacityUnblurred : panelOpacity;
    }
    readonly property int pillHeight: 30
    readonly property int pillRadius: 4
    readonly property int underlineHeight: 2
    readonly property int taskIconSize: 24
    readonly property int taskSlotWidth: 36
    readonly property int taskSlotHeight: 38
    // Taskbar icon magnification (the Hyprland dock's, minus the dock
    // growing): icons scale up from their bottom edge, out over the top of
    // the panel (into tooltipReserve), by distance from the cursor. Radius
    // and max are picked so neighbouring icons don't overlap at 36px slots.
    readonly property real taskMagnifyMax: 1.7
    readonly property int taskMagnifyRadius: 75
    // How far a fully magnified icon also rises (px); less magnified ones
    // rise proportionally.
    readonly property int taskMagnifyLift: 6
    // Launch bounce height (px) for taskbar icons.
    readonly property int taskBounceHeight: 10
    // Gap between the screen's top edge and the workspace name OSD /
    // rename field (WorkspaceNames).
    readonly property int workspaceOsdMargin: 16
    // Wait before the workspace OSD comes down after a switch, so it lands
    // as Wayfire's switch / expo zoom (350ms) ends instead of as it starts.
    readonly property int workspaceOsdDelay: 300
    // Window title cards on taskbar icon hover (PreviewState,
    // modules/TaskPreview.qml). Disabled for now, not removed.
    readonly property bool taskPreviewsEnabled: false

    // The sidebar is a two-column start menu; the left (pinned apps +
    // notifications) column is sidebarLeftWidth, the right one takes the rest.
    readonly property int sidebarWidth: 860
    readonly property int sidebarLeftWidth: 460
    // Gap between the sidebar and the screen's left edge / the panel.
    readonly property int sidebarMargin: 8

    // Portrait (rotated) screen: Panel.qml switches to its compact layout,
    // and shell.qml keeps the panel/sidebar out of Wayfire's blur.
    function isPortrait(screen) {
        return screen !== null && screen !== undefined && screen.height > screen.width;
    }

    // Must match `bars` in cava/cava.conf.
    readonly property int visualizerBarCount: 12
    readonly property int pillPadding: 9
    // Extra vertical room above the visible panel, reserved in the panel
    // window (but not in the layer-shell exclusive zone) so tooltips have
    // somewhere to actually paint -- a wlr-layer-shell surface can't render
    // pixels outside its own buffer, so without this the tooltip Rectangles
    // would be clipped out of existence the instant they cross the panel's
    // top edge.
    readonly property int tooltipReserve: 60
    readonly property int animFast: 140
    readonly property int animMed: 260
    readonly property int animSlow: 420

    readonly property int easeOutExpo: Easing.OutExpo
    readonly property int easeOutBack: Easing.OutBack
    readonly property int easeOutCubic: Easing.OutCubic
}
