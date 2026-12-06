import QtQuick
import "../" as Root

// Bottom-edge drag handle for dropdown panels. Drag up to shrink the panel
// (its content then scrolls); drag down to grow it back; double-click to go
// back to automatic sizing. Reports the wanted dropdown height through
// `resized`, in pixels, relative to where the drag started.
MouseArea {
    id: root
    property real currentHeight: 0      // dropdown height right now
    property real minHeight: 110
    property real maxHeight: 600
    property bool shown: true
    readonly property bool dragging: pressed
    signal resized(real height)
    signal reset()

    height: 16
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    visible: shown
    hoverEnabled: true
    preventStealing: true
    cursorShape: Qt.SizeVerCursor

    property real _startY: 0
    property real _startH: 0
    onPressed: function (m) {
        _startY = mapToGlobal(m.x, m.y).y
        _startH = currentHeight
    }
    onPositionChanged: function (m) {
        if (!pressed) return
        var dy = mapToGlobal(m.x, m.y).y - _startY
        root.resized(Math.max(minHeight, Math.min(maxHeight, _startH + dy)))
    }
    onDoubleClicked: root.reset()

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -1
        width: root.pressed ? 44 : (root.containsMouse ? 36 : 26)
        height: 4
        radius: 2
        color: root.pressed ? Root.Theme.accent : Root.Theme.subtext
        opacity: root.pressed ? 0.95 : (root.containsMouse ? 0.7 : 0.22)
        Behavior on width { Anim { kind: "spatialFast" } }
        Behavior on opacity { Anim { kind: "effects" } }
        Behavior on color { CAnim {} }
    }
}
