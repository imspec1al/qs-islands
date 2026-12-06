import QtQuick

// Caelestia's Anim: "default spatial" (500ms, springy) for movement,
// "standard large" (600ms, M3 standard curve) for the fade.
NumberAnimation {
    property bool large: false
    duration: large ? 600 : 500
    easing.type: Easing.BezierSpline
    easing.bezierCurve: large ? [0.2, 0, 0, 1, 1, 1] : [0.38, 1.21, 0.22, 1, 1, 1]
}
