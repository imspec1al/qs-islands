import QtQuick
import "../" as Root

// Tiny breathing dot for "working…" states.
Rectangle {
    implicitWidth: 8
    implicitHeight: 8
    radius: 4
    color: Root.Theme.accent
    SequentialAnimation on opacity {
        running: parent !== null && visible
        loops: Animation.Infinite
        NumberAnimation { to: 0.2; duration: 450; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
    }
}
