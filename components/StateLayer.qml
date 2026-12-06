import QtQuick
import QtQuick.Shapes
import "../" as Root

// Drop-in interaction layer for anything clickable: a soft hover tint plus a
// ripple that blooms from the exact point you pressed, clipped to the
// parent's rounded shape. Put it as the first child of a Rectangle (it picks
// up that Rectangle's radius) and handle `onClicked`.
//
//   Rectangle {
//       radius: 12
//       StateLayer { onClicked: doThing() }
//   }
MouseArea {
    id: root

    property bool disabled: false
    property color tint: Root.Theme.text
    property real hoverOpacity: 0.07
    property real pressOpacity: 0.14
    property real radius: parent && parent.radius !== undefined ? parent.radius : 0
    // Optionally squish the parent a touch while held; set false for things
    // that already animate their own scale.
    property bool pressScale: true
    // About 6px of total shrink on the long side, capped, so small buttons
    // squish visibly and wide rows only dip a little.
    property real pressedScale: 1 - Math.min(0.08, 6 / Math.max(1, Math.max(width, height)))
    property bool showHover: true

    property real pressX: width / 2
    property real pressY: height / 2
    property real rippleRadius: 0

    readonly property real cr: Math.max(0, Math.min(radius, width / 2, height / 2))
    readonly property real endRadius: {
        const dx = Math.max(pressX, width - pressX)
        const dy = Math.max(pressY, height - pressY)
        return Math.sqrt(dx * dx + dy * dy) * 1.15
    }

    anchors.fill: parent
    enabled: !disabled
    hoverEnabled: true
    cursorShape: disabled ? Qt.ArrowCursor : Qt.PointingHandCursor

    onPressed: function (e) {
        if (pressScale && parent) { pop.stop(); squish.to = pressedScale; squish.restart() }
        pressX = e.x
        pressY = e.y
        fade.stop()
        rippling = true
        rippleRadius = 0
        glowOpacity = root.pressOpacity
        bloom.restart()
    }
    onReleased: { if (!bloom.running) fade.restart(); release() }
    onCanceled: { fade.restart(); release() }

    function release() {
        if (pressScale && parent) { squish.stop(); pop.restart() }
    }

    // Press feedback: squish the parent, then spring it back with a little
    // overshoot. (Parents that bind their own `scale` should set
    // pressScale: false.)
    NumberAnimation {
        id: squish
        target: root.parent
        property: "scale"
        duration: 90
        easing.type: Easing.OutCubic
    }
    Anim {
        id: pop
        kind: "spatialFast"
        target: root.parent
        property: "scale"
        to: 1
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cr
        color: root.tint
        opacity: root.showHover && root.containsMouse && !root.disabled ? root.hoverOpacity : 0
        Behavior on opacity { Anim { kind: "effects" } }
    }

    // The ripple is a Shape (GPU path + gradient). Hundreds of rows each
    // carrying an idle one is real cost, so it only exists while a ripple is
    // actually on screen.
    property bool rippling: false
    property real glowOpacity: 0
    Loader {
        id: glowLoader
        anchors.fill: parent
        active: root.rippling
        sourceComponent: Shape {
            opacity: root.glowOpacity
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: root.tint
                fillGradient: RadialGradient {
                    centerX: root.pressX; centerY: root.pressY
                    centerRadius: Math.max(0.01, root.rippleRadius)
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0; color: Qt.alpha(root.tint, 1) }
                    GradientStop { position: 0.75; color: Qt.alpha(root.tint, 1) }
                    GradientStop { position: 1; color: Qt.alpha(root.tint, 0) }
                }

                startX: root.cr
                startY: 0
                PathLine { x: root.width - root.cr; y: 0 }
                PathArc { x: root.width; y: root.cr; radiusX: root.cr; radiusY: root.cr }
                PathLine { x: root.width; y: root.height - root.cr }
                PathArc { x: root.width - root.cr; y: root.height; radiusX: root.cr; radiusY: root.cr }
                PathLine { x: root.cr; y: root.height }
                PathArc { x: 0; y: root.height - root.cr; radiusX: root.cr; radiusY: root.cr }
                PathLine { x: 0; y: root.cr }
                PathArc { x: root.cr; y: 0; radiusX: root.cr; radiusY: root.cr }
            }
        }
    }

    NumberAnimation {
        id: bloom
        target: root
        property: "rippleRadius"
        from: 0
        to: root.endRadius
        duration: 380
        easing.type: Easing.OutCubic
        onFinished: if (!root.pressed) fade.restart()
    }
    NumberAnimation {
        id: fade
        target: root
        property: "glowOpacity"
        to: 0
        duration: 360
        easing.type: Easing.OutCubic
        onFinished: root.rippling = false
    }
}
