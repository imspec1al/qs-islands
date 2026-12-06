import QtQuick
import "../" as Root

// Animated switch: the knob stretches while held and springs to its side.
Rectangle {
    id: root
    property bool checked: false
    property color trackOn: Root.Theme.accent
    signal toggled()

    implicitWidth: 40
    implicitHeight: 22
    radius: height / 2
    color: checked ? trackOn : Root.Theme.track
    Behavior on color { CAnim {} }

    Rectangle {
        id: knob
        readonly property real rest: root.height - 6
        width: area.pressed ? rest + 6 : rest
        height: rest
        radius: height / 2
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        color: root.checked ? Root.Theme.textOnAccent : Root.Theme.text
        Behavior on x { Anim { kind: "spatialFast" } }
        Behavior on width { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim {} }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -4
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
