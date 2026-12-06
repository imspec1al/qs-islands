import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import "../../../" as Root
import "../../../components"
import "../../../Services" as Services

Item {
    id: page
    readonly property int preferredWidth: 480
    readonly property int preferredHeight: 500
    readonly property var notifications: Services.NotificationHistory.server.trackedNotifications
    readonly property int notificationCount: Services.NotificationHistory.activeCount
    property var controller

    onVisibleChanged: if (visible) Services.NotificationHistory.markSeen()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg
        spacing: Root.Theme.spacingMd

        RowLayout {
            Layout.fillWidth: true

            ColumnLayout {
                spacing: 1
                Text { font.family: Root.Theme.displayFamily; text: "Notifications"; font.pixelSize: 22; font.weight: Font.Light; color: Root.Theme.text }
                Text {
                    font.family: Root.Theme.fontFamily
                    text: page.notificationCount === 0 ? "You’re all caught up" : page.notificationCount + " active"
                    font.pixelSize: Root.Theme.fontSizeSm
                    color: Root.Theme.subtext
                }
            }
            Item { Layout.fillWidth: true }
            Chip {
                // Always visible so the layout never jumps; dims when empty.
                text: "Clear all"
                icon: "󰆴"
                disabled: page.notificationCount === 0
                onClicked: Services.NotificationHistory.clear()
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.notifications
            spacing: Root.Theme.spacingSm

            SmartWheel { flick: list; controller: page.controller }

            add: Transition {
                ParallelAnimation {
                    Anim { property: "opacity"; from: 0; to: 1; kind: "effects" }
                    Anim { property: "scale"; from: 0.92; to: 1; kind: "spatial" }
                }
            }
            remove: Transition { Anim { property: "opacity"; to: 0; kind: "effects" } }
            displaced: Transition { Anim { property: "y"; kind: "spatialFast" } }

            delegate: Rectangle {
                id: card
                required property var modelData
                width: ListView.view.width
                height: cardContent.implicitHeight + Root.Theme.spacingMd * 2
                radius: Root.Theme.cornerRadius
                color: cardHover.hovered ? Root.Theme.surfaceRaised : Root.Theme.surface
                border.width: 1
                border.color: cardHover.hovered ? Root.Theme.accentDim : Root.Theme.border
                scale: cardHover.hovered ? 1.008 : 1
                Behavior on color { CAnim {} }
                Behavior on border.color { CAnim {} }
                Behavior on scale { Anim { kind: "spatialFast" } }

                RowLayout {
                    id: cardContent
                    anchors.fill: parent
                    anchors.margins: Root.Theme.spacingMd
                    spacing: Root.Theme.spacingSm

                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 38; Layout.preferredHeight: 38
                        radius: 12; color: Root.Theme.overlay; clip: true
                        Image {
                            anchors.fill: parent; anchors.margins: 7
                            source: card.modelData.image || Quickshell.iconPath(card.modelData.appIcon || "application-default-icon")
                            fillMode: Image.PreserveAspectFit; asynchronous: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { font.family: Root.Theme.fontFamily; text: card.modelData.appName || "Notification"; color: Root.Theme.accent; font.pixelSize: Root.Theme.fontSizeXs; font.bold: true }
                        Text { font.family: Root.Theme.displayFamily; text: card.modelData.summary || "Notification"; color: Root.Theme.text; font.pixelSize: Root.Theme.fontSizeMd; font.weight: Font.Normal; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        Text {
                            font.family: Root.Theme.fontFamily
                            visible: (card.modelData.body || "") !== ""
                            text: card.modelData.body || ""; color: Root.Theme.subtext
                            font.pixelSize: Root.Theme.fontSizeSm; Layout.fillWidth: true
                            wrapMode: Text.WordWrap; textFormat: Text.PlainText
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6
                            Chip {
                                visible: Services.NotificationHistory.canOpen(card.modelData)
                                text: "Open"
                                icon: "󰏌"
                                primary: true
                                onClicked: Services.NotificationHistory.openNotification(card.modelData)
                            }
                            Repeater {
                                model: card.modelData.actions || []
                                delegate: Chip {
                                    required property var modelData
                                    visible: modelData.identifier !== "default"
                                    text: modelData.text
                                    onClicked: modelData.invoke()
                                }
                            }
                            Chip {
                                text: "Close"
                                onClicked: Services.NotificationHistory.closeNotification(card.modelData)
                            }
                        }
                    }
                }
                HoverHandler { id: cardHover }
            }

            Text {
                anchors.centerIn: parent
                visible: page.notificationCount === 0
                text: "󰂚\nNo notifications"
                horizontalAlignment: Text.AlignHCenter
                color: Root.Theme.muted; font.family: Root.Theme.iconFontFamily; font.pixelSize: 24
            }
        }
    }
}
