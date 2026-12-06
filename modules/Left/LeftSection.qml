import QtQuick
import QtQuick.Layouts
import Quickshell.Services.SystemTray
import "../../" as Root

ColumnLayout {
    id: root
    spacing: 0

    signal requestSearch()

    property SystemTrayItem activeApp: null
    property int maxDropdownHeight: 400
    property bool keepOpen: false
    readonly property alias dropdown: dropdown
    // Pill width needed: the icon row, or the open menu's widest entry.
    readonly property real contentWidth: Math.max(iconRow.implicitWidth, dropdown.wantWidth)

    Timer {
        id: closeDelay
        interval: 260
        onTriggered: {
            if (!dropdownHover.hovered && !root.keepOpen && root.activeApp !== null)
                root.activeApp = null
        }
    }

    function hoverApp(item, hovered) {
        if (hovered && item && item.hasMenu) {
            closeDelay.stop()
            root.activeApp = item
        } else {
            closeDelay.restart()
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Root.Theme.barHeight
        implicitWidth: iconRow.implicitWidth

        // Pinned to the left edge so the icons stay put under the cursor
        // while the pill widens to fit a menu.
        RowLayout {
            id: iconRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Root.Theme.spacingMd

            Launcher {
                Layout.alignment: Qt.AlignVCenter
                onRequestSearch: root.requestSearch()
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 14
                Layout.alignment: Qt.AlignVCenter
                color: Root.Theme.border
            }

            Workspaces { Layout.alignment: Qt.AlignVCenter }

            BackgroundApps {
                Layout.alignment: Qt.AlignVCenter
                onAppEntered: function(item) { root.hoverApp(item, true) }
                onAppExited: function(item) { root.hoverApp(item, false) }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: dropdown.implicitHeight + (root.activeApp !== null ? Root.Theme.spacingSm : 0)
        implicitWidth: dropdown.implicitWidth

        LeftDropdown {
            id: dropdown
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.topMargin: root.activeApp !== null ? Root.Theme.spacingSm : 0
            width: Math.max(dropdown.wantWidth, root.contentWidth)
            app: root.activeApp
            maxHeight: root.maxDropdownHeight
            onCloseRequested: root.activeApp = null
        }

        HoverHandler {
            id: dropdownHover
            onHoveredChanged: {
                if (dropdownHover.hovered) closeDelay.stop()
                else closeDelay.restart()
            }
        }
    }
}
