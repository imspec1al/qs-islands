import QtQuick
import "../" as Root

// Up / big value / down stepper. Steps once on press and, if you keep
// holding, repeats faster and faster; the mouse wheel steps too.
Item {
    id: st
    property string value: ""
    signal stepUp()
    signal stepDown()
    implicitWidth: 64
    implicitHeight: 70

    Rectangle { anchors.fill: parent; radius: 16; color: Root.Theme.surface }

    WheelHandler {
        onWheel: function (e) {
            if (e.angleDelta.y > 0) st.stepUp()
            else if (e.angleDelta.y < 0) st.stepDown()
        }
    }

    // press-and-hold auto-repeat
    property int _dir: 0
    property int _ticks: 0
    function _hold(dir) { _dir = dir; _ticks = 0; holdTimer.interval = 380; holdTimer.restart() }
    function _release() { _dir = 0; holdTimer.stop() }
    Timer {
        id: holdTimer
        repeat: true
        onTriggered: {
            if (st._dir > 0) st.stepUp(); else if (st._dir < 0) st.stepDown()
            st._ticks += 1
            // speeds up the longer it is held
            interval = st._ticks > 18 ? 25 : (st._ticks > 6 ? 45 : 85)
        }
    }

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 20
        radius: 16
        color: "transparent"
        StateLayer { id: upLayer; pressScale: false }
        Connections {
            target: upLayer
            function onPressedChanged() {
                if (upLayer.pressed) { st.stepUp(); st._hold(1) } else st._release()
            }
        }
        Text { anchors.centerIn: parent; text: "󰅃"; font.family: Root.Theme.iconFontFamily; font.pixelSize: 14; color: Root.Theme.subtext }
    }
    Text {
        anchors.centerIn: parent
        text: st.value
        color: Root.Theme.text
        font.family: Root.Theme.displayFamily
        font.pixelSize: 28
        font.weight: Font.Light
    }
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 20
        radius: 16
        color: "transparent"
        StateLayer { id: downLayer; pressScale: false }
        Connections {
            target: downLayer
            function onPressedChanged() {
                if (downLayer.pressed) { st.stepDown(); st._hold(-1) } else st._release()
            }
        }
        Text { anchors.centerIn: parent; text: "󰅀"; font.family: Root.Theme.iconFontFamily; font.pixelSize: 14; color: Root.Theme.subtext }
    }
}
