import QtQuick
import QtQuick.Shapes
import ".."

// Panel background in the rEFInd / Plymouth "overview stripes" style
// (~/.config/refind/gen-assets.py): three bands, Theme.panelStripes
// [left, centre, right]. The two outer blocks are mirror images with the same
// width (`sideWidth`, measured along the bottom edge, set by Panel.qml to fit
// the wider side group); their inner edges slant at the boot background's
// slope, leaning outward towards the bottom like the sides of a trapezoid, so
// the centre band is wider at the bottom.
// Painted opaque (centre band underneath, outer blocks on top, so the
// antialiased edges leave no seam); the whole item is layered and made
// translucent once (set `opacity`).
Item {
    id: root

    property real sideWidth: width / 4
    readonly property real drift: height * Theme.panelStripeSlope
    readonly property var colors: Theme.panelStripes

    layer.enabled: true

    Rectangle {
        anchors.fill: parent
        color: root.colors[1]
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: root.colors[0]
            startX: 0; startY: 0
            PathLine { x: root.sideWidth + root.drift; y: 0 }
            PathLine { x: root.sideWidth; y: root.height }
            PathLine { x: 0; y: root.height }
            PathLine { x: 0; y: 0 }
        }
        ShapePath {
            strokeWidth: -1
            fillColor: root.colors[2]
            startX: root.width; startY: 0
            PathLine { x: root.width - root.sideWidth - root.drift; y: 0 }
            PathLine { x: root.width - root.sideWidth; y: root.height }
            PathLine { x: root.width; y: root.height }
            PathLine { x: root.width; y: 0 }
        }
    }
}
