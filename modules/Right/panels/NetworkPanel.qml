import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: root

    property int maxHeight: 520
    readonly property int preferredWidth: 320
    // Height follows the content: header + status + however many networks
    // there are (capped, then the list scrolls) + the open password row.
    readonly property int preferredHeight: col.implicitHeight

    // Opening the panel is what populates the AP list; scan() is
    // rate-limited internally, and setPanelVisible lets the service stop
    // doing full re-scans once the panel closes.
    onVisibleChanged: {
        Services.NetworkService.setPanelVisible(visible)
        if (!visible) closePassword()
    }

    // Network whose password row is open, plus what's been typed so far.
    // The text lives up here (not in the list delegate) so a background
    // refresh rebuilding the list can never wipe a half-typed password.
    property string pendingSsid: ""
    property string pendingText: ""
    property bool showPassword: false
    // 802.1X (enterprise) sign-in also needs a username and, optionally, a
    // restriction on the EAP family ("auto" tries them all).
    property bool pendingEnterprise: false
    property string pendingUser: ""
    property string pendingEap: "auto"
    readonly property bool wantsKeyboard: pendingSsid !== ""

    function openPassword(ssid, enterprise) {
        pendingText = ""
        pendingUser = ""
        pendingEap = "auto"
        showPassword = false
        pendingEnterprise = !!enterprise
        pendingSsid = ssid
    }
    function closePassword() { pendingSsid = ""; pendingText = ""; pendingUser = "" }
    readonly property bool canSubmit: pendingEnterprise
        ? (pendingUser.length > 0 && pendingText.length > 0) : pendingText.length > 0
    function submit() {
        if (pendingSsid === "" || !canSubmit) return
        if (pendingEnterprise)
            Services.NetworkService.connectEnterprise(pendingSsid, pendingUser, pendingText, pendingEap)
        else
            Services.NetworkService.connectTo(pendingSsid, pendingText)
        closePassword()
    }

    // A saved/open attempt that failed for credential reasons reopens the
    // password row for exactly that network.
    Connections {
        target: Services.NetworkService
        function onNeedsPasswordForChanged() {
            if (Services.NetworkService.needsPasswordFor !== "")
                root.openPassword(Services.NetworkService.needsPasswordFor, false)
        }
        function onNeedsEnterpriseForChanged() {
            if (Services.NetworkService.needsEnterpriseFor !== "")
                root.openPassword(Services.NetworkService.needsEnterpriseFor, true)
        }
    }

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
                text: "Wi-Fi"
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: Root.Theme.fontSizeMd
                font.weight: Font.Normal
                Layout.fillWidth: true
            }
            Toggle {
                checked: Services.NetworkService.wifiEnabled
                onToggled: Services.NetworkService.toggleWifi()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: Services.NetworkService.wifiEnabled

            Text {
                text: Services.NetworkService.connected ? "Connected · " + Services.NetworkService.ssid : "Not connected"
                color: Services.NetworkService.connected ? Root.Theme.subtext : Root.Theme.muted
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Chip {
                visible: Services.NetworkService.connected
                text: "Disconnect"
                danger: true
                onClicked: Services.NetworkService.disconnect()
            }
            Chip {
                text: Services.NetworkService.connecting ? "Connecting…" : (Services.NetworkService.scanning ? "Scanning…" : "Refresh")
                icon: "󰑐"
                disabled: Services.NetworkService.connecting || Services.NetworkService.scanning
                onClicked: Services.NetworkService.scan(true)
            }
        }

        // Status / error line - slides open only when there is something to say.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: msg.text !== "" ? msg.implicitHeight + 8 : 0
            clip: true
            opacity: msg.text !== "" ? 1 : 0
            Behavior on Layout.preferredHeight { Anim { kind: "spatialFast" } }
            Behavior on opacity { Anim { kind: "effects" } }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 2
                anchors.bottomMargin: 2
                radius: Root.Theme.smallRadius
                color: Services.NetworkService.connectionFailed ? Qt.alpha(Root.Theme.bad, 0.12) : Root.Theme.surfaceRaised
                Behavior on color { CAnim {} }
                Text {
                    id: msg
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    text: Services.NetworkService.connectionMessage
                    color: Services.NetworkService.connectionFailed ? Root.Theme.bad : Root.Theme.subtext
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                    elide: Text.ElideRight
                }
            }
        }

        // Captive portal: shown while the network wants a web sign-in.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Services.NetworkService.portalUrl !== "" ? 40 : 0
            visible: Layout.preferredHeight > 1
            opacity: Services.NetworkService.portalUrl !== "" ? 1 : 0
            clip: true
            radius: Root.Theme.smallRadius
            color: Root.Theme.accentContainer
            Behavior on Layout.preferredHeight { Anim { kind: "spatialFast" } }
            Behavior on opacity { Anim { kind: "effects" } }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8
                Text { text: "󰖟"; font.family: Root.Theme.iconFontFamily; font.pixelSize: 16; color: Root.Theme.accent }
                Text {
                    Layout.fillWidth: true
                    text: "Sign-in required"
                    color: Root.Theme.text
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeSm
                    elide: Text.ElideRight
                }
                Chip { text: "Open"; primary: true; onClicked: Services.NetworkService.openPortal() }
            }
        }

        Text {
            visible: Services.NetworkService.wifiEnabled && Services.NetworkService.accessPoints.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 6
            Layout.bottomMargin: 6
            horizontalAlignment: Text.AlignHCenter
            text: Services.NetworkService.scanning ? "Looking for networks…" : "No networks found"
            color: Root.Theme.muted
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
        }
        Text {
            visible: !Services.NetworkService.wifiEnabled
            Layout.fillWidth: true
            Layout.topMargin: 6
            Layout.bottomMargin: 6
            horizontalAlignment: Text.AlignHCenter
            text: "Wi-Fi is off"
            color: Root.Theme.muted
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Root.Theme.border }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: contentHeight
            // Full height: the dropdown's own scroll area scrolls the whole
            // panel, so there is exactly one scroller (smooth, no nesting).
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            visible: Services.NetworkService.wifiEnabled && count > 0
            model: Services.NetworkService.accessPoints
            spacing: 3

            displaced: Transition { Anim { property: "y"; kind: "spatialFast" } }

            delegate: Item {
                id: row
                required property var modelData
                readonly property bool open: root.pendingSsid === modelData.ssid
                width: ListView.view.width
                height: apRow.height + (open ? pwBox.height + 4 : 0)
                Behavior on height { Anim { kind: "spatialFast" } }

                Rectangle {
                    id: apRow
                    width: parent.width
                    height: 36
                    radius: Root.Theme.innerRadius
                    color: row.modelData.active ? Root.Theme.accentContainer
                        : (row.open ? Root.Theme.surfaceRaised : "transparent")
                    Behavior on color { CAnim {} }

                    StateLayer {
                        onClicked: {
                            var ap = row.modelData
                            if (ap.active) return
                            if (ap.secure && !Services.NetworkService.isKnown(ap.ssid))
                                root.pendingSsid === ap.ssid ? root.closePassword() : root.openPassword(ap.ssid, ap.enterprise)
                            else
                                Services.NetworkService.connectTo(ap.ssid, "")
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        Text {
                            text: ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"][Services.NetworkService.level(row.modelData.signal)]
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 16
                            color: row.modelData.active ? Root.Theme.accent : Root.Theme.subtext
                        }
                        Text {
                            text: row.modelData.ssid
                            color: row.modelData.active ? Root.Theme.accent : Root.Theme.text
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSm
                            font.weight: row.modelData.active ? Font.DemiBold : Font.Normal
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: row.modelData.enterprise
                            text: "󰒃"
                            font.family: Root.Theme.iconFontFamily
                            color: Root.Theme.muted
                            font.pixelSize: 13
                        }
                        Chip {
                            visible: Services.NetworkService.isKnown(row.modelData.ssid)
                            text: "Forget"
                            danger: true
                            onClicked: Services.NetworkService.forgetNetwork(row.modelData.ssid)
                        }
                        Text {
                            visible: row.modelData.secure
                            text: "󰌾"
                            font.family: Root.Theme.iconFontFamily
                            color: Root.Theme.muted
                            font.pixelSize: 13
                        }
                        Text {
                            visible: row.modelData.active
                            text: "󰄬"
                            font.family: Root.Theme.iconFontFamily
                            color: Root.Theme.accent
                            font.pixelSize: 15
                        }
                    }
                }

                // Inline password entry: opens under the tapped network.
                Rectangle {
                    id: pwBox
                    anchors.top: apRow.bottom
                    anchors.topMargin: 4
                    width: parent.width
                    height: root.pendingEnterprise ? 122 : 46
                    radius: Root.Theme.innerRadius
                    color: Root.Theme.surfaceRaised
                    opacity: row.open ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { Anim { kind: "effects" } }

                    onVisibleChanged: if (visible && row.open) focusRetry.restart()
                    Connections {
                        target: row
                        function onOpenChanged() { if (row.open) focusRetry.restart() }
                    }
                    Component.onCompleted: if (row.open) focusRetry.restart()
                    // The bar window only becomes keyboard-focusable a beat
                    // after wantsKeyboard flips, so keep asking until the
                    // field actually has focus.
                    Timer {
                        id: focusRetry
                        interval: 70
                        repeat: true
                        property int tries: 0
                        onTriggered: {
                            pwField.forceActiveFocus()
                            if (pwField.activeFocus || ++tries > 12) { stop(); tries = 0 }
                        }
                    }

                    ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 6

                    // enterprise only: username + EAP family
                    StyledField {
                        visible: root.pendingEnterprise
                        Layout.fillWidth: true
                        placeholderText: "Username / identity"
                        text: row.open ? root.pendingUser : ""
                        onTextEdited: root.pendingUser = text
                        onAccepted: pwField.forceActiveFocus()
                        Keys.onEscapePressed: root.closePassword()
                    }
                    RowLayout {
                        visible: root.pendingEnterprise
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: "Method"
                            color: Root.Theme.muted
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeXs
                        }
                        Chip { text: "Auto"; primary: root.pendingEap === "auto"; onClicked: root.pendingEap = "auto" }
                        Chip { text: "PEAP"; primary: root.pendingEap === "peap"; onClicked: root.pendingEap = "peap" }
                        Chip { text: "TTLS"; primary: root.pendingEap === "ttls"; onClicked: root.pendingEap = "ttls" }
                        Item { Layout.fillWidth: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        StyledField {
                            id: pwField
                            Layout.fillWidth: true
                            placeholderText: root.pendingEnterprise ? "Password" : "Password for " + row.modelData.ssid
                            echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            text: row.open ? root.pendingText : ""
                            onTextEdited: root.pendingText = text
                            onAccepted: root.submit()
                            Keys.onEscapePressed: root.closePassword()
                        }
                        Rectangle {
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            radius: 15
                            color: "transparent"
                            StateLayer { onClicked: root.showPassword = !root.showPassword }
                            Text {
                                anchors.centerIn: parent
                                text: root.showPassword ? "󰈈" : "󰈉"
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 15
                                color: Root.Theme.subtext
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            radius: 15
                            color: root.canSubmit ? Root.Theme.accent : Root.Theme.track
                            Behavior on color { CAnim {} }
                            StateLayer {
                                tint: Root.Theme.textOnAccent
                                disabled: !root.canSubmit
                                onClicked: root.submit()
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "󰁔"
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 16
                                color: root.canSubmit ? Root.Theme.textOnAccent : Root.Theme.muted
                            }
                        }
                    }
                    }
                }
            }
        }
    }
}
