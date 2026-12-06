import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

Item {
    id: root
    property bool active: false
    signal entered()
    signal exited()
    signal tapped()
    signal requestCalendar()

    property date now: new Date()
    // "hh:mm" is 24-hour in Qt's format strings; "h:mm AP" gives 12-hour
    // with an AM/PM suffix.
    readonly property string label: Qt.formatDateTime(now, "ddd d MMM  h:mm AP")

    implicitWidth: clockText.implicitWidth + 20
    implicitHeight: 28

    Rectangle {
        anchors.fill: parent
        radius: Root.Theme.smallRadius + 1
        color: root.active ? Root.Theme.accentContainer : "transparent"
        Behavior on color { CAnim {} }
        StateLayer {
            onClicked: {
                root.tapped()
                root.requestCalendar()
            }
        }
    }

    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: root.now = new Date()
    }

    Text {
        id: clockText
        anchors.centerIn: parent
        color: root.active ? Root.Theme.accent : Root.Theme.text
        Behavior on color { CAnim {} }
        font.family: Root.Theme.displayFamily; font.weight: Font.Normal
        font.pixelSize: Root.Theme.fontSizeMd
        text: root.label
    }

    // Small badge for pending reminders, visible even before hovering.
    Rectangle {
        visible: Services.TodoService.pendingCount > 0
        width: 6; height: 6; radius: 3
        color: Root.Theme.accent
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 2
    }

    HoverHandler {
        id: hover
        onHoveredChanged: hover.hovered ? root.entered() : root.exited()
    }
}
