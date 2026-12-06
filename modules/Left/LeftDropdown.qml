import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import "../../" as Root
import "../../components"

// A tray icon's context menu, drawn inline under the left pill.
//  - width: reports the widest entry (`wantWidth`) so the pill grows to fit
//    instead of eliding text
//  - height: the real number of entries, up to `maxHeight`, then it scrolls
//  - submenus open in place with a Back row instead of being unreachable
Item {
    id: root
    property SystemTrayItem app: null
    property int maxHeight: 400
    signal closeRequested()

    // Keep showing the last app's menu while the pill animates shut.
    property SystemTrayItem lastApp: null
    property var stack: []                       // submenu entries drilled into
    readonly property var currentEntry: stack.length > 0 ? stack[stack.length - 1] : null

    readonly property real minWidth: 200
    readonly property real maxWidth: 380
    property real _want: 0
    readonly property real wantWidth: app !== null || lastApp !== null
        ? Math.max(minWidth, Math.min(maxWidth, _want)) : 0
    function bump(w) { if (w > _want) _want = w }

    onAppChanged: {
        if (app !== null) {
            lastApp = app
            stack = []
            _want = 0
        }
    }

    function push(entry) { _want = 0; stack = stack.concat([entry]); list.positionViewAtBeginning() }
    function pop() { _want = 0; stack = stack.slice(0, -1); list.positionViewAtBeginning() }

    readonly property int rowHeight: 32
    readonly property int headerHeight: stack.length > 0 ? rowHeight + 4 : 0
    readonly property real contentH: headerHeight + list.contentHeight
    implicitHeight: root.app !== null ? Math.min(maxHeight, Math.max(rowHeight, contentH)) : 0
    implicitWidth: wantWidth

    QsMenuOpener {
        id: opener
        menu: root.currentEntry ? root.currentEntry : (root.lastApp ? root.lastApp.menu : null)
    }

    // Back row for submenus
    Rectangle {
        id: backRow
        visible: root.stack.length > 0
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.rowHeight
        radius: Root.Theme.innerRadius
        color: Root.Theme.surfaceRaised
        StateLayer { onClicked: root.pop() }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            spacing: 8
            Text {
                text: "󰁍"
                font.family: Root.Theme.iconFontFamily
                font.pixelSize: 15
                color: Root.Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: root.currentEntry ? root.currentEntry.text.replace(/_/g, "") : ""
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs + 1
                font.weight: Font.DemiBold
                color: Root.Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    ListView {
        id: list
        anchors.top: parent.top
        anchors.topMargin: root.headerHeight
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(0, root.implicitHeight - root.headerHeight)
        clip: true
        spacing: 2
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        model: opener.children

        SmartWheel { flick: list }

        delegate: Item {
            id: entry
            required property QsMenuEntry modelData
            readonly property bool sep: modelData.isSeparator
            width: ListView.view.width
            height: sep ? 9 : root.rowHeight

            // Report how wide this entry wants to be.
            readonly property real want: 14 + 22 + label.implicitWidth + (modelData.hasChildren ? 26 : 14) + 8
            Component.onCompleted: if (!sep) root.bump(want)
            onWantChanged: if (!sep) root.bump(want)

            Rectangle {
                visible: entry.sep
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                height: 1
                color: Root.Theme.border
            }

            Rectangle {
                visible: !entry.sep
                anchors.fill: parent
                radius: Root.Theme.innerRadius
                color: "transparent"

                StateLayer {
                    disabled: !entry.modelData.enabled
                    onClicked: {
                        if (entry.modelData.hasChildren) {
                            root.push(entry.modelData)
                        } else {
                            entry.modelData.triggered()
                            root.closeRequested()
                        }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    // check / radio / icon slot
                    Item {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Text {
                            visible: entry.modelData.buttonType !== QsMenuButtonType.None
                            anchors.centerIn: parent
                            text: entry.modelData.buttonType === QsMenuButtonType.RadioButton
                                ? (entry.modelData.checkState === Qt.Checked ? "󰐾" : "󰄱")
                                : (entry.modelData.checkState === Qt.Checked ? "󰄲" : "󰄱")
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 14
                            color: entry.modelData.checkState === Qt.Checked ? Root.Theme.accent : Root.Theme.muted
                        }
                        Image {
                            visible: entry.modelData.buttonType === QsMenuButtonType.None && entry.modelData.icon !== ""
                            anchors.fill: parent
                            source: entry.modelData.icon
                            sourceSize.width: 32
                            sourceSize.height: 32
                            asynchronous: true
                            smooth: true
                        }
                    }
                    Text {
                        id: label
                        Layout.fillWidth: true
                        // "_" marks the mnemonic in dbusmenu text
                        text: entry.modelData.text.replace(/_(.)/g, "$1")
                        elide: Text.ElideRight
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeXs + 1
                        color: entry.modelData.enabled ? Root.Theme.text : Root.Theme.muted
                    }
                    Text {
                        visible: entry.modelData.hasChildren
                        text: "󰅂"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 14
                        color: Root.Theme.subtext
                    }
                }
            }
        }
    }
}
