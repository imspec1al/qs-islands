import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: root

    property int maxHeight: 520
    readonly property int preferredWidth: 340
    readonly property int preferredHeight: col.implicitHeight

    // A PIN request needs a real text field; a passkey confirmation just
    // needs yes/no buttons, so only the former needs a keyboard grab.
    readonly property bool wantsKeyboard: Services.BluetoothService.pairingRequest !== null
        && Services.BluetoothService.pairingRequest.kind === "pin"

    onWantsKeyboardChanged: if (wantsKeyboard) pinFocus.restart()
    Timer {
        id: pinFocus
        interval: 70; repeat: true
        property int tries: 0
        onTriggered: {
            pinField.forceActiveFocus()
            if (pinField.activeFocus || ++tries > 12) { stop(); tries = 0 }
        }
    }

    readonly property var bt: Services.BluetoothService

    ColumnLayout {
        id: col
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Root.Theme.spacingSm

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: "Bluetooth"
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: Root.Theme.fontSizeMd
                font.weight: Font.Normal
                Layout.fillWidth: true
            }
            Toggle {
                checked: root.bt.powered
                onToggled: root.bt.toggle()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.bt.powered
            Text {
                text: root.bt.connected ? "Connected · " + root.bt.connectedDeviceName : "No device connected"
                color: root.bt.connected ? Root.Theme.subtext : Root.Theme.muted
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Chip {
                text: root.bt.discovering ? "Stop scan" : "Scan"
                icon: root.bt.discovering ? "󰓛" : "󰑐"
                primary: root.bt.discovering
                onClicked: root.bt.discovering ? root.bt.stopDiscovery() : root.bt.startDiscovery()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: root.bt.lastError !== "" ? 28 : 0
            clip: true
            opacity: root.bt.lastError !== "" ? 1 : 0
            Behavior on Layout.preferredHeight { Anim { kind: "spatialFast" } }
            Behavior on opacity { Anim { kind: "effects" } }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 2; anchors.bottomMargin: 2
                radius: Root.Theme.smallRadius
                color: Qt.alpha(Root.Theme.bad, 0.12)
                Text {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    text: root.bt.lastError
                    color: Root.Theme.bad
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Root.Theme.border }

        // Pairing prompt: whatever the bluetooth agent asked for.
        Rectangle {
            id: prompt
            Layout.fillWidth: true
            readonly property bool shown: root.bt.pairingRequest !== null
            Layout.preferredHeight: shown ? promptCol.implicitHeight + 20 : 0
            clip: true
            opacity: shown ? 1 : 0
            radius: Root.Theme.innerRadius
            color: Root.Theme.accentContainer
            Behavior on Layout.preferredHeight { Anim { kind: "spatialFast" } }
            Behavior on opacity { Anim { kind: "effects" } }

            ColumnLayout {
                id: promptCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    text: root.bt.pairingRequest ? root.bt.pairingRequest.text : ""
                    color: Root.Theme.text
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeSm
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.bt.pairingRequest && root.bt.pairingRequest.kind === "pin"
                    spacing: 6
                    StyledField {
                        id: pinField
                        Layout.fillWidth: true
                        placeholderText: "PIN"
                        onAccepted: { root.bt.respondToPairing(true, text); text = "" }
                        Keys.onEscapePressed: root.bt.respondToPairing(false)
                    }
                    Chip { text: "Pair"; primary: true; onClicked: { root.bt.respondToPairing(true, pinField.text); pinField.text = "" } }
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.bt.pairingRequest && root.bt.pairingRequest.kind === "confirm"
                    spacing: 8
                    Item { Layout.fillWidth: true }
                    Chip { text: "No"; onClicked: root.bt.respondToPairing(false) }
                    Chip { text: "Yes"; primary: true; onClicked: root.bt.respondToPairing(true) }
                }
            }
        }

        Text {
            visible: !root.bt.powered
            Layout.fillWidth: true
            Layout.topMargin: 6; Layout.bottomMargin: 6
            horizontalAlignment: Text.AlignHCenter
            text: "Bluetooth is off"
            color: Root.Theme.muted
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
        }
        Text {
            visible: root.bt.powered && root.bt.devices.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 6; Layout.bottomMargin: 6
            horizontalAlignment: Text.AlignHCenter
            text: root.bt.discovering ? "Searching for devices…" : "No paired devices - tap Scan"
            color: Root.Theme.muted
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: contentHeight
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            visible: root.bt.powered && count > 0
            model: root.bt.devices
            spacing: 3

            displaced: Transition { Anim { property: "y"; kind: "spatialFast" } }

            delegate: Rectangle {
                id: dev
                required property var modelData
                readonly property string pending: modelData.pending || ""
                width: ListView.view.width
                height: 40
                radius: Root.Theme.innerRadius
                color: modelData.connected ? Root.Theme.accentContainer : "transparent"
                Behavior on color { CAnim {} }

                // Tapping the row does the obvious thing: connect, or
                // disconnect if already connected; unpaired -> pair.
                StateLayer {
                    disabled: dev.pending !== "" && dev.pending !== "failed"
                    onClicked: {
                        if (dev.modelData.connected) root.bt.disconnectDevice(dev.modelData.mac)
                        else if (dev.modelData.paired) root.bt.connectDevice(dev.modelData.mac)
                        else root.bt.pairDevice(dev.modelData.mac)
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: dev.modelData.connected ? "󰂱" : (dev.modelData.paired ? "󰂯" : "󰂲")
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 16
                        color: dev.modelData.connected ? Root.Theme.accent : Root.Theme.subtext
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: dev.modelData.label
                            color: Root.Theme.text
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSm
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: dev.pending === "connecting" ? "Connecting…"
                                : dev.pending === "disconnecting" ? "Disconnecting…"
                                : dev.pending === "pairing" ? "Pairing…"
                                : dev.pending === "failed" ? "Failed"
                                : dev.modelData.connected ? "Connected"
                                : dev.modelData.linkOnly ? "Linked, not paired with this device"
                                : dev.modelData.paired ? "Paired" : "Available"
                            color: dev.pending === "failed" ? Root.Theme.bad
                                : dev.modelData.connected ? Root.Theme.accent : Root.Theme.muted
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeXs - 1
                        }
                    }
                    Chip {
                        visible: dev.modelData.paired && !dev.modelData.connected && dev.pending === ""
                        text: "Forget"
                        danger: true
                        onClicked: root.bt.forgetDevice(dev.modelData.mac)
                    }
                    // little busy indicator while a command is in flight
                    Rectangle {
                        visible: dev.pending !== "" && dev.pending !== "failed"
                        Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4
                        color: Root.Theme.accent
                        SequentialAnimation on opacity {
                            running: parent.visible
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 450; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }
        }
    }
}
