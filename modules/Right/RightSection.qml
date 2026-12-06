import QtQuick
import QtQuick.Layouts
import "../../" as Root
import "../../components"

ColumnLayout {
    id: root
    spacing: 0

    signal requestCalendar()

    // "" when nothing is open. Whichever trigger last reported itself
    // hovered (or was clicked to pin open) drives which content the
    // shared dropdown below shows.
    property string activeSection: ""
    readonly property alias dropdown: dropdown
    readonly property alias wantsKeyboard: dropdown.wantsKeyboard
    property int maxDropdownHeight: 520
    // Width the pill needs: the icon row, or the open panel if wider.
    readonly property real contentWidth: Math.max(iconRow.implicitWidth, dropdown.implicitWidth)

    Timer {
        id: closeDelay
        interval: 260
        onTriggered: {
            // Never auto-close while a text field in the panel is waiting
            // for typing (wifi password, bluetooth PIN, reminder text).
            if (!dropdownHover.hovered && !root.wantsKeyboard && !root.keepOpen
                    && root.pinnedSection === "" && root.activeSection !== "")
                root.activeSection = ""
        }
    }

    // Clicking an icon pins its panel open until that icon is clicked again
    // (or another icon is clicked, which moves the pin). While pinned,
    // hovering other icons / leaving the pill does nothing.
    property string pinnedSection: ""
    // Set while the user is dragging the pill's resize handle.
    property bool keepOpen: false

    function hoverSection(name, hovered) {
        if (root.pinnedSection !== "") return
        if (hovered) {
            closeDelay.stop()
            root.activeSection = name
        } else {
            closeDelay.restart()
        }
    }

    function toggleSection(name) {
        if (root.pinnedSection === name) {
            root.pinnedSection = ""
            root.activeSection = ""
        } else {
            root.pinnedSection = name
            root.activeSection = name
        }
    }

    // Fixed-height band exactly matching leftPill's height, with the icon
    // row centered inside it - mirrors how LeftSection sits centered
    // inside leftPill. Previously the row was just anchored with a top
    // margin, so the right pill's compact-state height didn't match
    // leftPill's at all (it was taller, and off-center vertically) even
    // though visually they're supposed to be the same size sitting on the
    // same line.
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Root.Theme.barHeight
        // Layout.fillWidth stretches this to the ColumnLayout's width, but
        // that width is itself derived from the ColumnLayout's
        // implicitWidth, which for a plain Item child falls back to 0
        // unless told otherwise - so the icon row's actual width has to be
        // fed back up explicitly here, or the whole pill collapses to
        // whatever the (usually narrower) dropdown area happens to need.
        implicitWidth: iconRow.implicitWidth

        // Pinned to the right edge so the icons never slide around under
        // the cursor when the pill widens to fit a panel.
        RowLayout {
        id: iconRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Root.Theme.spacingSm

        Network {
            Layout.alignment: Qt.AlignVCenter
            active: root.activeSection === "network"
            pinned: root.pinnedSection === "network"
            onEntered: root.hoverSection("network", true)
            onExited: root.hoverSection("network", false)
            onTapped: root.toggleSection("network")
        }

        Bluetooth {
            Layout.alignment: Qt.AlignVCenter
            active: root.activeSection === "bluetooth"
            pinned: root.pinnedSection === "bluetooth"
            onEntered: root.hoverSection("bluetooth", true)
            onExited: root.hoverSection("bluetooth", false)
            onTapped: root.toggleSection("bluetooth")
        }

        Audio {
            Layout.alignment: Qt.AlignVCenter
            active: root.activeSection === "audio"
            pinned: root.pinnedSection === "audio"
            onEntered: root.hoverSection("audio", true)
            onExited: root.hoverSection("audio", false)
            onTapped: root.toggleSection("audio")
        }

        Brightness {
            Layout.alignment: Qt.AlignVCenter
            active: root.activeSection === "brightness"
            pinned: root.pinnedSection === "brightness"
            onEntered: root.hoverSection("brightness", true)
            onExited: root.hoverSection("brightness", false)
            onTapped: root.toggleSection("brightness")
        }

        // Notifications intentionally do NOT get a right-pill icon/dropdown -
        // they live in the center hub (its own page, plus the same
        // peek/toast treatment as wifi/bluetooth events) so there's exactly
        // one place notifications show up instead of two competing UIs.

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 14
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            Layout.alignment: Qt.AlignVCenter
            color: Root.Theme.border
        }

        Battery {
            Layout.alignment: Qt.AlignVCenter
            active: root.activeSection === "battery"
            pinned: root.pinnedSection === "battery"
            onEntered: root.hoverSection("battery", true)
            onExited: root.hoverSection("battery", false)
            onTapped: root.toggleSection("battery")
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 14
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            Layout.alignment: Qt.AlignVCenter
            color: Root.Theme.border
        }

        Clock {
            Layout.alignment: Qt.AlignVCenter
            active: root.activeSection === "clock"
            onEntered: root.hoverSection("clock", true)
            onExited: root.hoverSection("clock", false)
            onRequestCalendar: root.requestCalendar()
        }
        }
    }

    Item {
        Layout.fillWidth: true
        // Plain sum, no Behavior here: dropdown.implicitHeight already
        // animates itself in RightDropdown.qml. Animating this wrapper's
        // height *again* on top of that meant the pill visibly expanded in
        // two separate steps - this outer Behavior would coast to a stop
        // chasing a target that was itself still moving, "settle", then
        // visibly jump again once the inner animation caught up a frame
        // later. Following the single animated source directly (here, and
        // in rightPill.height in Bar.qml) gives one smooth motion instead.
        Layout.preferredHeight: dropdown.implicitHeight + (activeSection !== "" ? Root.Theme.spacingSm : 0)
        implicitWidth: dropdown.implicitWidth

        RightDropdown {
            id: dropdown
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: activeSection !== "" ? Root.Theme.spacingSm : 0
            // Wide enough for the panel *or* the icon row, whichever is wider
            // (both are target sizes, so this does not change while the pill
            // animates), anchored right so it never looks shifted.
            width: Math.max(dropdown.fixedWidth, root.contentWidth)
            section: root.activeSection
            maxHeight: root.maxDropdownHeight
            Behavior on anchors.topMargin { Anim { kind: "effects" } }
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
