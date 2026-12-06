import QtQuick
import "../" as Root

// The shell's one surface style: tinted fill, hairline border, soft top
// highlight, and a border that warms to the accent while `open`.
Rectangle {
    id: root
    property bool open: false
    property bool highlight: true

    color: Root.Theme.surface
    radius: Root.Theme.compactRadius
    border.width: Root.Theme.borderWidth
    border.color: open ? Root.Theme.borderLit : Root.Theme.pillBorder
    Behavior on border.color { CAnim {} }
    Behavior on color { CAnim {} }
    clip: true

    Rectangle {
        visible: root.highlight
        anchors.fill: parent
        anchors.margins: root.border.width
        radius: Math.max(0, root.radius - root.border.width)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(Root.Theme.accent, 0.035) }
            GradientStop { position: 0.5; color: Qt.alpha(Root.Theme.accent, 0.0) }
        }
    }
}
