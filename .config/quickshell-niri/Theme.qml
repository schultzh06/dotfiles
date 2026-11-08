pragma Singleton
import QtQuick
import Quickshell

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

    // Single accent used throughout the bar/dock. The Behavior means every
    // binding using Theme.accent animates if this ever changes.
    property color accent: lavender
    Behavior on accent {
        ColorAnimation { duration: animSlow; easing.type: easeOutCubic }
    }

    // Icon source for an app/pin: a theme icon name (Papirus), or a path to
    // one of this shell's own icons (e.g. "icons/arch.svg", relative to the
    // shell dir) or an absolute file path.
    function iconSource(name) {
        if (!name) return "";
        if (name.startsWith("/")) return "file://" + name;
        if (name.endsWith(".svg") || name.endsWith(".png")) return "file://" + Quickshell.shellPath(name);
        return Quickshell.iconPath(name, true);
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

    readonly property string fontFamily: "Inter"
    readonly property string iconFontFamily: "Symbols Nerd Font"

    readonly property int barHeight: 32

    // Sidebar (Sidebar.qml, ported from quickshell-flat): opened by the
    // bar's Arch tile, slides in from the left under the bar.
    readonly property int sidebarWidth: 400
    readonly property int underlineHeight: 2
    readonly property var launcherCommand: ["sh", "-c", "pkill wofi || wofi --show drun --style ~/.config/wofi/niri.css"]
    readonly property int radius: 8
    readonly property int pillPadding: 9
    // Extra vertical room below the visible bar, reserved in the panel
    // window (but not in the layer-shell exclusive zone) so tooltips have
    // somewhere to actually paint -- a wlr-layer-shell surface can't render
    // pixels outside its own buffer, so without this the tooltip Rectangles
    // would be clipped out of existence the instant they cross the bar's
    // bottom edge.
    readonly property int tooltipReserve: 60
    // Accent-fade border ring around the bar and dock (Bar.qml barBorderGlow,
    // Dock.qml dockBorderGlow). Off for a minimal look; the code stays put.
    readonly property bool barDockGradientsEnabled: false

    readonly property int animFast: 140
    readonly property int animMed: 260
    readonly property int animSlow: 420

    readonly property int easeOutExpo: Easing.OutExpo
    readonly property int easeOutBack: Easing.OutBack
    readonly property int easeOutCubic: Easing.OutCubic

    // Dock
    readonly property int dockIconSize: 44
    readonly property int dockIconSpacing: 10
    // Slot width of the divider between apps and the launcher/utility
    // section (the drawn line itself is thinner, centered in this).
    readonly property int dockSeparatorWidth: 6
    // Window-preview popup on dock icon hover (Dock.qml previewEntry /
    // modules/DockPreview.qml). Disabled for now, not removed.
    readonly property bool dockPreviewsEnabled: false
    readonly property real dockMaxScale: 1.7
    readonly property int dockInfluenceRadius: 92
    readonly property int dockMarginBottom: 10
    readonly property int dockPadding: 10
    // How tall the edge-hover reveal trigger is while the dock is hidden --
    // deliberately tiny so it doesn't eat a chunk of the screen; the full
    // dock-sized hit area only exists while it's actually shown.
    readonly property int dockRevealStripHeight: 4
    // Same idea, horizontally: several icons near the cursor can be
    // magnified at once (their influence radii overlap), which widens the
    // row well beyond its resting width. Reserve enough on each side for
    // ~3 icons at full magnification simultaneously -- generous on purpose,
    // it's just reserved window space, not rendered content.
    readonly property int dockHorizontalHeadroom: Math.round(dockIconSize * (dockMaxScale - 1) * 3)

    // Now-playing widgets flanking the center clock. Art and visualizer are
    // the same size so the cluster stays visually symmetric around the clock.
    readonly property int mediaSquareSize: barHeight - 6
    readonly property int mediaClusterSpacing: 8
    readonly property int visualizerBarCount: 5
    // cava runs in stereo: visualizerBarCount bars per channel (bar flanks
    // the clock: left channel on its left, right channel on its right).
    readonly property int cavaBarCount: visualizerBarCount * 2
    readonly property real visualizerBarWidth: 3
    readonly property real visualizerBarSpacing: 3
}
