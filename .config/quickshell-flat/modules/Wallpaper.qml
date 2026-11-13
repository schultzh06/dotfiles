import QtQuick
import "../"

// Animated "Mocha aurora" wallpaper (window in shell.qml): shaders/
// wallpaper.frag drawn full screen. Ribbons are tinted with the live accent
// (plus a neighbouring secondary hue) and pulse with the music: cava levels
// from MediaState are split into bass/mid/treble and smoothed here, and bass
// also speeds the flow up. `running: false` freezes it (used while a
// fullscreen window covers the output). Edit the .frag, then run
// shaders/build.sh -- Qt loads the compiled .qsb.
Item {
    id: root
    property bool running: true
    // Screen name: share the animation clock (WallpaperState.times) with
    // other copies on the same screen (desktop <-> lock screen).
    property string syncKey: ""

    function _stored() {
        return syncKey !== "" ? WallpaperState.times[syncKey] : undefined;
    }
    Component.onCompleted: {
        var t = _stored();
        if (t !== undefined) shader.time = t;
    }

    // Accents in the blue family get mauve as their second colour; the rest
    // lean blue.
    readonly property bool _blueish: ["blue", "sapphire", "sky", "lavender", "teal"].indexOf(Theme.accentName) >= 0
    readonly property color secondary: Theme.mix(Theme.accent, _blueish ? Theme.mauve : Theme.blue, 0.65)

    property real _bass: 0
    property real _mid: 0
    property real _treble: 0

    function _avg(lv, from, to) {
        var s = 0;
        for (var i = from; i < to; i++) s += (lv[i] || 0);
        return s / Math.max(1, to - from) / 100;
    }

    Timer {
        id: tick
        interval: Math.round(1000 / Theme.wallpaperFps)
        repeat: true
        running: root.running && root.visible
        property double last: 0
        onRunningChanged: last = 0
        onTriggered: {
            var now = Date.now();
            if (!last) {
                // (Re)started: pick up where the other copy got to.
                var t = root._stored();
                if (t !== undefined) shader.time = t;
            }
            var dt = last ? Math.min((now - last) / 1000, 0.1) : 0;
            last = now;

            var lv = MediaState.levels;
            var n = lv.length;
            // Rise fast, fall slow, so beats flash and then fade.
            function follow(cur, target) { return cur + (target - cur) * (target > cur ? 0.35 : 0.06); }
            root._bass = follow(root._bass, root._avg(lv, 0, Math.round(n * 0.25)));
            root._mid = follow(root._mid, root._avg(lv, Math.round(n * 0.25), Math.round(n * 0.65)));
            root._treble = follow(root._treble, root._avg(lv, Math.round(n * 0.65), n));

            shader.time += dt * (1.0 + root._bass * 1.5);
            if (root.syncKey !== "") WallpaperState.times[root.syncKey] = shader.time;
        }
    }

    ShaderEffect {
        id: shader
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("../shaders/wallpaper.frag.qsb")

        property real time: 0
        property real bass: root._bass
        property real mid: root._mid
        property real treble: root._treble
        property size resolution: Qt.size(width, height)
        property color accent: Theme.accent
        property color secondary: root.secondary
        property color baseColor: Theme.base
        property color crustColor: Theme.crust
        property color surfaceColor: Theme.surface0
        // Nebula, stars, orbs and the third ribbon.
        property color mauveColor: Theme.mauve
        property color blueColor: Theme.blue
        property color tealColor: Theme.teal
        property color peachColor: Theme.peach
        property color rosewaterColor: Theme.rosewater
        property color lavenderColor: Theme.lavender
        property color skyColor: Theme.sky
        property color yellowColor: Theme.yellow
        property color pinkColor: Theme.pink
        property color greenColor: Theme.green
    }
}
