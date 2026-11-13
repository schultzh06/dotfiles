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

    // Single accent used throughout the bar/dock, picked by Mocha name in
    // ~/.config/wayfire/profiles/accent -- the same file quickshell-flat,
    // tmux and hyprland.lua (borders, on reload) read. Watched live, so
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
        printErrors: false
        onFileChanged: reload()
    }
    // textChanged fires on the first load and on every reload.
    property Connections accentFileWatcher: Connections {
        target: root.accentFile
        function onTextChanged() {
            var name = root.accentFile.text().trim();
            if (name in root.palette) root.accentName = name;
        }
    }

    // Desktop-only eye candy (the laptop stays minimal): arch-matx.
    property FileView hostnameFile: FileView { path: "/etc/hostname"; blockLoading: true }
    readonly property bool isDesktop: hostnameFile.text().trim() === "arch-matx"
    // Animated shader wallpaper (Wallpaper.qml, copied from quickshell-flat).
    readonly property bool shaderWallpaper: isDesktop
    // The motion is slow: 60 looks as smooth as 240 at a quarter of the repaints.
    readonly property int wallpaperFps: 60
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

    readonly property string fontFamily: "Inter"
    readonly property string iconFontFamily: "Symbols Nerd Font"

    readonly property int barHeight: 32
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

    // Expo (workspace overview) mode. Each workspace card is a scaled-down
    // replica of the monitor itself -- windows sit at their real on-screen
    // position/size (scaled), not in a uniform icon grid -- so every card
    // is this same width regardless of how many windows it holds.
    readonly property int expoPreviewWidth: 300
    // Scrolling-layout workspaces get wider cards to show the whole tape, up
    // to this multiple of expoPreviewWidth; longer tapes zoom out instead.
    readonly property real expoMaxWidthFactor: 2.5
    readonly property int expoWorkspaceSpacing: 32
    readonly property int expoWorkspacePadding: 14
    // Layout: "grid" (wrapping rows of cards) or "column" (niri-style:
    // workspaces stacked vertically, the selected one centred, the rest
    // peeking in above/below; wheel/arrows scroll the stack).
    readonly property string expoLayout: "column"
    // Column layout: each card's preview is this fraction of the screen height.
    readonly property real expoColumnHeight: 0.42

    // ── Expo animation knobs (QML SpringAnimation: `spring` = stiffness,
    // `damping` 0..1, lower = more overshoot; `mass` = heavier/slower).
    // Open/close zoom: the current workspace shrinks from the real desktop
    // into its card (and the picked card grows back out on close).
    readonly property real expoZoomSpring: 2.6
    readonly property real expoZoomDamping: 0.5
    readonly property real expoZoomMass: 1.0
    // Closing: stiffer and critically damped (no overshoot past the screen).
    readonly property real expoCloseSpring: 4.5
    readonly property real expoCloseDamping: 0.75
    // The overlay crossfades to the live screen over the last this-much of
    // the close (progress 1 -> 0), and unmaps below expoCloseUnmapAt.
    readonly property real expoCloseFade: 0.35
    readonly property real expoCloseUnmapAt: 0.04
    // Every other card popping in (staggered) and out.
    readonly property real expoCardSpring: 3.4
    readonly property real expoCardDamping: 0.4
    readonly property int expoStagger: 45            // ms between cards
    readonly property real expoCardFromScale: 0.86   // cards grow from this
    readonly property int expoCardRise: 40           // ...and rise this many px
    // Hover / keyboard selection of cards and windows, the column scroll and
    // dragged windows springing back.
    readonly property real expoHoverSpring: 6.0
    readonly property real expoHoverDamping: 0.42
    readonly property real expoCardHoverScale: 1.025
    readonly property real expoTileHoverScale: 1.06
    readonly property real expoScrollSpring: 3.5
    readonly property real expoScrollDamping: 0.38
    // Glows (RectangularShadow, cheap): selected card and hovered window.
    readonly property real expoGlowBlur: 28
    readonly property real expoGlowAlpha: 0.55
    readonly property int expoTileRadius: 6          // on-screen px at any zoom
    // Backdrop: the aurora wallpaper (desktop) drawn again behind the cards,
    // dimmed, zooming back from this scale and slowed to this speed.
    readonly property real expoBackdropDim: 0.4
    readonly property real expoBackdropZoom: 1.08
    readonly property real expoWallpaperSpeed: 0.3
    // Fallback backdrop (no shader wallpaper, i.e. the laptop).
    readonly property real expoScrimAlpha: 0.7
    // Drag a window this many px before it detaches from its card.
    readonly property int expoDragThreshold: 8

    // Hold-Super navigation hints (SuperHints.qml)
    readonly property int superHintDelay: 600       // ms of holding Super before they appear
    readonly property int superHintIconSize: 28
    readonly property int superHintEdgeMargin: 16
    readonly property int superHintBottomMargin: 100 // clears the dock's resting height, while it's showing
    readonly property int superHintFadeDuration: 180
    readonly property int superHintPopDuration: 360   // arrows sliding (and fading) in from their edges
    readonly property int superHintMorphDuration: 220 // icons/pills animating as their contents change
    readonly property real superHintBackgroundAlpha: 0.55
    readonly property int superHintPopDistance: 48

    // Now-playing widgets flanking the center clock. Art and visualizer are
    // the same size so the cluster stays visually symmetric around the clock.
    readonly property int mediaSquareSize: barHeight - 6
    readonly property int mediaClusterSpacing: 8
    readonly property int visualizerBarCount: 5
    readonly property real visualizerBarWidth: 3
    readonly property real visualizerBarSpacing: 3
}
