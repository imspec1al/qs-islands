import QtQuick
import "../" as Root

// A small island that *melts* out of the center island and back into it.
//
//   progress 0  - fully absorbed: nothing visible, part of the hub
//   progress 0..1 - a droplet swells out of the hub's edge, joined to it by
//                   a bridge that stretches and thins until it lets go
//   progress 1  - a free-standing pill beside the hub
//
// `shown` (there is something to show) and `merged` (the hub has expanded
// onto this satellite's page) drive progress; hovering it briefly, or
// clicking, emits `activated()`. It sits below the hub in z-order so its
// inner end tucks behind the hub.
PillSurface {
    id: sat
    property bool shown: false
    property bool merged: false
    property int side: -1                 // -1 = left of the hub, +1 = right
    property real centerX: 0              // x of the bar's centre
    property real hubWidth: 0             // hub's current (animated) width
    property real targetHubWidth: 0       // hub's final width (for the input mask)
    property real gap: 10
    property real overlap: 8              // how far inside the hub the droplet starts
    property bool interactive: true       // hover / tap emit activated()
    property real maskWidth: 0            // input-mask width when content width animates (0 = fullWidth)
    default property alias content: holder.data
    readonly property alias hoverHandler: hover
    signal activated()

    readonly property real fullWidth: holder.implicitWidth + 28
    readonly property real fullHeight: Root.Theme.barHeight
    readonly property real maskW: maskWidth > 0 ? maskWidth : fullWidth

    readonly property bool out: shown && !merged
    property real progress: out ? 1 : 0
    // slower out than in: melting out should feel unhurried
    Behavior on progress { Anim { kind: "spatialSlow"; duration: sat.out ? 820 : 560 } }

    readonly property real p: Math.max(0, Math.min(1, progress))

    // the droplet grows in both directions as it emerges
    width: Math.max(0, fullWidth * progress)
    height: fullHeight * (0.42 + 0.58 * Math.min(1, p * 1.5))
    radius: height / 2
    clip: false

    // positions: nearest edge sits just inside the hub and eases out to `gap`
    readonly property real edge: centerX + side * hubWidth / 2
    readonly property real nearX: edge + side * (gap * p - overlap * (1 - p))
    x: side < 0 ? nearX - width : nearX
    y: Root.Theme.barMargin + (fullHeight - height) / 2

    // final resting position (stable: for the input mask)
    readonly property real targetX: side < 0
        ? centerX - targetHubWidth / 2 - gap - maskW
        : centerX + targetHubWidth / 2 + gap

    opacity: Math.min(1, p * 7)
    visible: progress > 0.004

    // the bridge: joins the droplet to the hub and thins out as it separates
    Rectangle {
        id: neck
        readonly property real thick: sat.fullHeight * Math.max(0, 0.86 - sat.p * 1.05)
        height: thick
        radius: height / 2
        color: Root.Theme.surface
        visible: thick > 0.5
        y: (sat.height - height) / 2
        // spans from inside the droplet to well inside the hub
        width: Math.max(0, sat.gap * sat.p + sat.overlap * (1 - sat.p) + 16)
        x: sat.side < 0 ? sat.width - 6 : -width + 6
        z: -1
    }

    Item {
        id: holder
        anchors.centerIn: parent
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
        // content appears only once the droplet has mostly formed
        opacity: Math.max(0, (sat.p - 0.6) / 0.4)
        scale: 0.6 + 0.4 * opacity
    }

    // brief hover delay so merely passing the pointer over doesn't trigger it
    Timer { id: hoverDelay; interval: 120; onTriggered: if (sat.interactive && hover.hovered && sat.out && sat.p > 0.9) sat.activated() }
    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: if (hovered) hoverDelay.restart(); else hoverDelay.stop()
    }
    TapHandler { enabled: sat.interactive; onTapped: if (sat.out && sat.p > 0.9) sat.activated() }
}
