import QtQuick
import QtQuick.Layouts
import "../" as Root
import "../Services" as Services

// "When should this go off?" card shared by the right-pill Reminders panel
// and the Calendar page: quick presets, an AM/PM time picker, a day stepper
// (or a fixed date from the calendar), and weekday toggles for repeating.
Rectangle {
    id: root

    // Calendar page passes the date picked in its grid instead of showing
    // the Today/Tomorrow stepper.
    property bool useFixedDate: false
    property date fixedDate: new Date()

    property int hour12: 9              // 1..12
    property int minute: 0
    property bool pm: false
    property int dayOffset: 0           // 0 = today (stepper mode)
    property var repeatDays: []         // 0 = Sunday .. 6 = Saturday

    readonly property int hour24: (hour12 % 12) + (pm ? 12 : 0)
    readonly property bool repeating: repeatDays.length > 0

    function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() }

    // The first time it will go off.
    readonly property double scheduledAt: {
        if (repeating) {
            var from = useFixedDate ? Math.max(Date.now(), startOfDay(fixedDate) - 1) : Date.now()
            return Services.TodoService.nextOccurrence(repeatDays, hour24, minute, from)
        }
        var d = useFixedDate ? new Date(fixedDate) : new Date()
        if (!useFixedDate) d.setDate(d.getDate() + dayOffset)
        d.setHours(hour24, minute, 0, 0)
        return d.getTime()
    }
    readonly property bool inPast: !repeating && scheduledAt <= Date.now()
    // What to actually store: a time already gone today means tomorrow.
    readonly property double effectiveAt: inPast && !useFixedDate ? scheduledAt + 86400000 : scheduledAt

    function dayLabel(offset) {
        if (offset === 0) return "Today"
        if (offset === 1) return "Tomorrow"
        var d = new Date(); d.setDate(d.getDate() + offset)
        return Qt.formatDate(d, "ddd, MMM d")
    }
    function timeLabel() { return hour12 + ":" + String(minute).padStart(2, "0") + " " + (pm ? "PM" : "AM") }
    function setTime(h24, m) { pm = h24 >= 12; hour12 = (h24 % 12) === 0 ? 12 : h24 % 12; minute = m }
    function preset(minutesFromNow) {
        // exact: "+1 hour" means exactly an hour from now
        var d = new Date(Date.now() + minutesFromNow * 60000)
        repeatDays = []
        dayOffset = Math.round((startOfDay(d) - startOfDay(new Date())) / 86400000)
        setTime(d.getHours(), d.getMinutes() % 60)
    }
    function toggleDay(d) {
        var a = repeatDays.slice(), i = a.indexOf(d)
        if (i === -1) a.push(d); else a.splice(i, 1)
        repeatDays = a
    }
    function reset() { repeatDays = []; dayOffset = 0 }

    readonly property string summary: repeating
        ? "Every " + Services.TodoService.repeatLabel(repeatDays).toLowerCase().replace("every day", "day") + " at " + timeLabel()
        : (useFixedDate ? Qt.formatDate(fixedDate, "ddd, MMM d") + " at "
                        : (inPast ? "Tomorrow at " : dayLabel(dayOffset) + " at ")) + timeLabel()

    implicitHeight: col.implicitHeight + 24
    radius: Root.Theme.innerRadius + 2
    color: Root.Theme.surfaceRaised

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 10

        Flow {
            Layout.fillWidth: true
            spacing: 6
            Chip { text: "+1 hour"; onClicked: root.preset(60) }
            Chip {
                text: "Tonight"
                onClicked: { root.repeatDays = []; root.dayOffset = new Date().getHours() >= 20 ? 1 : 0; root.setTime(20, 0) }
            }
            Chip { text: "Tomorrow 9 AM"; onClicked: { root.repeatDays = []; root.dayOffset = 1; root.setTime(9, 0) } }
        }

        // hour : minute  AM/PM
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6

            TimeStepper {
                value: String(root.hour12)
                onStepUp: root.hour12 = root.hour12 % 12 + 1
                onStepDown: root.hour12 = (root.hour12 + 10) % 12 + 1
            }
            Text {
                text: ":"
                color: Root.Theme.subtext
                font.family: Root.Theme.displayFamily
                font.pixelSize: 28
                font.weight: Font.Light
            }
            TimeStepper {
                value: String(root.minute).padStart(2, "0")
                onStepUp: root.minute = (root.minute + 1) % 60
                onStepDown: root.minute = (root.minute + 59) % 60
            }

            // AM | PM segmented switch with a sliding highlight
            Rectangle {
                Layout.leftMargin: 6
                Layout.preferredWidth: 78
                Layout.preferredHeight: 70
                radius: 16
                color: Root.Theme.surface
                Rectangle {
                    x: 4
                    y: root.pm ? parent.height / 2 : 4
                    width: parent.width - 8
                    height: parent.height / 2 - 4
                    radius: 12
                    color: Root.Theme.accent
                    Behavior on y { Anim { kind: "spatialFast" } }
                }
                Column {
                    anchors.fill: parent
                    Repeater {
                        model: ["AM", "PM"]
                        delegate: Item {
                            required property string modelData
                            required property int index
                            width: parent.width
                            height: parent.height / 2
                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeSm
                                font.bold: true
                                color: (index === 1) === root.pm ? Root.Theme.textOnAccent : Root.Theme.subtext
                                Behavior on color { CAnim {} }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pm = index === 1
                            }
                        }
                    }
                }
            }
        }

        // date (stepper) - hidden when the calendar supplies the date
        RowLayout {
            Layout.fillWidth: true
            visible: !root.useFixedDate
            spacing: 8
            opacity: root.repeating ? 0.35 : 1
            Behavior on opacity { Anim { kind: "effects" } }

            RoundNav { glyph: "󰅁"; enabled: root.dayOffset > 0 && !root.repeating; onClicked: root.dayOffset = Math.max(0, root.dayOffset - 1) }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.repeating ? "Repeats weekly" : root.dayLabel(root.dayOffset)
                color: Root.Theme.text
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
                font.weight: Font.DemiBold
            }
            RoundNav { glyph: "󰅂"; enabled: !root.repeating; onClicked: root.dayOffset += 1 }
        }

        // repeat days
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "Repeat"
                    color: Root.Theme.subtext
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                    font.weight: Font.Medium
                    Layout.fillWidth: true
                }
                Chip { text: "Daily"; onClicked: root.repeatDays = [0, 1, 2, 3, 4, 5, 6] }
                Chip { text: "Weekdays"; onClicked: root.repeatDays = [1, 2, 3, 4, 5] }
                Chip { visible: root.repeating; text: "None"; onClicked: root.repeatDays = [] }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: ["S", "M", "T", "W", "T", "F", "S"]
                    delegate: Item {
                        id: dayCell
                        required property string modelData
                        required property int index
                        readonly property bool picked: root.repeatDays.indexOf(index) !== -1
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        Rectangle {
                            anchors.centerIn: parent
                            width: 32; height: 32; radius: 16
                            color: dayCell.picked ? Root.Theme.accent : Root.Theme.surface
                            border.width: 1
                            border.color: dayCell.picked ? Root.Theme.accent : Root.Theme.border
                            scale: dayCell.picked ? 1.0 : 0.94
                            Behavior on color { CAnim {} }
                            Behavior on border.color { CAnim {} }
                            Behavior on scale { Anim { kind: "spatialFast" } }
                            StateLayer {
                                tint: dayCell.picked ? Root.Theme.textOnAccent : Root.Theme.text
                                pressScale: false
                                onClicked: root.toggleDay(dayCell.index)
                            }
                            Text {
                                anchors.centerIn: parent
                                text: dayCell.modelData
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeXs + 1
                                font.bold: true
                                color: dayCell.picked ? Root.Theme.textOnAccent : Root.Theme.subtext
                                Behavior on color { CAnim {} }
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: Root.Theme.accent
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeXs + 1
            text: root.summary
        }
    }
}
