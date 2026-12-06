import QtQuick
import QtQuick.Shapes
import "../" as Root

// Circular progress ring with a rounded cap and a smoothly animated sweep.
Item {
    id: root
    property real value: 0              // 0..100
    property color color: Root.Theme.accent
    property color trackColor: Root.Theme.track
    property real thickness: 7
    property string label: ""
    property int labelSize: 15
    implicitWidth: 64
    implicitHeight: 64

    property real shown: value
    Behavior on shown { Anim { kind: "spatial" } }

    readonly property real r: Math.min(width, height) / 2 - thickness / 2
    readonly property real sweep: 360 * Math.max(0, Math.min(100, shown)) / 100

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: root.thickness
            strokeColor: root.trackColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.r; radiusY: root.r
                startAngle: -90; sweepAngle: 359.9
            }
        }
        ShapePath {
            strokeWidth: root.thickness
            strokeColor: root.color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.r; radiusY: root.r
                startAngle: -90; sweepAngle: Math.max(0.1, root.sweep)
            }
        }
    }
    Text {
        anchors.centerIn: parent
        text: root.label !== "" ? root.label : Math.round(root.value) + "%"
        color: Root.Theme.text
        font.family: Root.Theme.displayFamily
        font.pixelSize: root.labelSize
        font.weight: Font.Normal
    }
}
