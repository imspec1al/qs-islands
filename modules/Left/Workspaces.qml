import QtQuick
import QtQuick.Controls.Basic
import "../../" as Root
import "../../Services" as Services
import "../../components"

Item {
    id: root
    implicitWidth: dotsRow.implicitWidth + 12
    implicitHeight: 28

    readonly property int activeId: Services.HyprlandService.activeWorkspaceId
    readonly property int startIndex: Math.floor((Math.max(1, activeId) - 1) / 5) * 5 + 1

    Row {
        id: dotsRow
        anchors.centerIn: parent
        spacing: 5

        Repeater {
            model: 5

            delegate: Rectangle {
                id: dot
                readonly property int wsId: root.startIndex + index
                readonly property bool active: wsId === root.activeId
                readonly property bool occupied: {
                    Services.HyprlandService.revision
                    return Services.HyprlandService.isOccupied(wsId)
                }

                anchors.verticalCenter: parent.verticalCenter
                width: active ? 24 : (occupied ? 10 : 7)
                height: 8
                radius: 4
                color: active ? Root.Theme.accent : (occupied ? Root.Theme.subtext : Root.Theme.muted)
                opacity: occupied || active ? 1 : 0.65

                scale: wsMouse.containsMouse ? 1.18 : 1
                Behavior on width { Anim { kind: "spatial" } }
                Behavior on color { CAnim {} }
                Behavior on opacity { Anim { kind: "effects" } }
                Behavior on scale { Anim { kind: "spatialFast" } }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Services.HyprlandService.activate(dot.wsId)
                }
            }
        }
    }

    // Scroll over the dots to change workspace. Mouse wheels send one big
    // step per notch while touchpads send a stream of tiny deltas, so both
    // are accumulated into "steps" and rate-limited, instead of switching on
    // every single event (or never, when a touchpad's deltas were too small
    // to cross the old check).
    property real wheelAccum: 0
    property bool wheelCooling: false
    Timer { id: wheelCooldown; interval: 140; onTriggered: root.wheelCooling = false }
    Timer { id: wheelReset; interval: 300; onTriggered: root.wheelAccum = 0 }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function (event) {
            var d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y * 2
            if (d === 0) return
            root.wheelAccum += d
            wheelReset.restart()
            if (root.wheelCooling || Math.abs(root.wheelAccum) < 60) return
            var dir = root.wheelAccum < 0 ? 1 : -1   // scroll down -> next
            root.wheelAccum = 0
            root.wheelCooling = true
            wheelCooldown.restart()

            if (Services.HyprlandService.activeSpecialWorkspace !== "") {
                Services.HyprlandService.toggleSpecial(Services.HyprlandService.activeSpecialWorkspace.replace("special:", ""))
                return
            }
            Services.HyprlandService.activate(Math.max(1, root.activeId + dir))
        }
    }
}
