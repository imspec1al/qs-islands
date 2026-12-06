import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Services.SystemTray
import "../../" as Root
import "../../components"

Row {
    id: root
    spacing: 6
    visible: SystemTray.items.values.length > 0

    signal appEntered(SystemTrayItem item)
    signal appExited(SystemTrayItem item)

    Repeater {
        model: SystemTray.items

        delegate: Rectangle {
            id: trayItem
            required property SystemTrayItem modelData

            width: 28; height: 28; radius: 14
            color: Root.Theme.surfaceRaised
            border.width: 1
            border.color: itemHover.hovered ? Root.Theme.borderLit : Root.Theme.border
            scale: itemHover.hovered ? 1.1 : 1.0
            Behavior on border.color { CAnim {} }
            Behavior on scale { Anim { kind: "spatialFast" } }

            // Pop in when an app appears in the tray.
            Component.onCompleted: appear.start()
            Anim { id: appear; kind: "spatialFast"; target: trayItem; property: "opacity"; from: 0; to: 1 }

            // The hover scale is bound above, so skip the press-squish.
            StateLayer { pressScale: false; onClicked: if (!trayItem.modelData.onlyMenu) trayItem.modelData.activate() }

            Image {
                anchors.centerIn: parent
                width: 16; height: 16
                asynchronous: true
                smooth: true
                source: trayItem.modelData.icon
            }

            ToolTip.visible: itemHover.hovered && trayItem.modelData.tooltipTitle !== ""
            ToolTip.text: trayItem.modelData.tooltipTitle
            ToolTip.delay: 400

            HoverHandler {
                id: itemHover
                onHoveredChanged: {
                    if (hovered) root.appEntered(trayItem.modelData)
                    else root.appExited(trayItem.modelData)
                }
            }
        }
    }
}
