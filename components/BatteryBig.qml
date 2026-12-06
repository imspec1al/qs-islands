import QtQuick
import QtQuick.Layouts
import "../" as Root
import "../Services" as Services

// A large battery: terminal nub, body that fills from the bottom, charging
// shimmer + bolt, with the state and power draw underneath.
Item {
    id: root
    readonly property real pct: Math.max(0, Math.min(100, Services.SystemStats.batteryPercent))
    readonly property bool charging: Services.SystemStats.batteryCharging
    readonly property bool low: pct <= 20 && !charging
    readonly property color fillColor: charging ? Root.Theme.accent : (low ? Root.Theme.bad : Root.Theme.accent)
    readonly property real watts: Services.SystemStats.batteryPowerWatts

    implicitWidth: 150

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // nub
            Rectangle {
                id: nub
                anchors.horizontalCenter: body.horizontalCenter
                anchors.top: parent.top
                width: 38; height: 9
                radius: 4
                color: root.pct >= 99 ? root.fillColor : Root.Theme.track
                Behavior on color { CAnim {} }
            }
            Rectangle {
                id: body
                anchors.top: nub.bottom
                anchors.topMargin: -2
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, 108)
                radius: 24
                color: Root.Theme.surfaceRaised
                border.width: 3
                border.color: Root.Theme.track
                clip: true

                // liquid-ish fill rising from the bottom
                Rectangle {
                    id: fill
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 5
                    height: Math.max(radius * 2, (parent.height - 10) * root.pct / 100)
                    radius: 19
                    color: root.fillColor
                    Behavior on height { Anim { kind: "spatial" } }
                    Behavior on color { CAnim {} }

                    // top highlight
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        height: parent.height * 0.5
                        radius: parent.radius
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#33ffffff" }
                            GradientStop { position: 1; color: "#00ffffff" }
                        }
                    }
                    SequentialAnimation on opacity {
                        running: root.charging && root.visible
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.72; duration: 1100; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 1100; easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) fill.opacity = 1
                    }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 0
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.charging
                        text: "󱐋"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 22
                        color: root.pct > 55 ? Root.Theme.textOnAccent : root.fillColor
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Math.round(root.pct) + "%"
                        font.family: Root.Theme.displayFamily
                        font.pixelSize: 28
                        font.weight: Font.Light
                        color: root.pct > 48 ? Root.Theme.textOnAccent : Root.Theme.text
                        Behavior on color { CAnim {} }
                    }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.charging ? "Charging" : (Services.SystemStats.batteryStatus === "Full" ? "Full" : "On battery")
            color: root.charging ? Root.Theme.accent : Root.Theme.text
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeMd
            font.weight: Font.DemiBold
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: !isNaN(root.watts)
            text: (root.charging ? "+" : "−") + root.watts.toFixed(1) + " W"
            color: Root.Theme.subtext
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: Services.BatteryService.timeText !== ""
            text: (root.charging ? "Full in " : "Empty in ") + Services.BatteryService.timeText
            color: Root.Theme.muted
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeXs
        }
    }
}
