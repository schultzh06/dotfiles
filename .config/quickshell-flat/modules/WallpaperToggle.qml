import QtQuick
import "../"

// Sidebar quick toggle for the live (shader) wallpaper: accent when
// animating, grey when frozen. See WallpaperState.
Pill {
    id: root
    horizontalPadding: 6
    tooltipText: WallpaperState.animate ? "Live wallpaper: on" : "Live wallpaper: paused"
    onClicked: WallpaperState.toggle()

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: WallpaperState.animate ? "" : "" // image / pause
        color: WallpaperState.animate ? Theme.accent : Theme.overlay0
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }
}
