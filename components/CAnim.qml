import QtQuick
import "../" as Root

ColorAnimation {
    duration: Root.Theme.effectsDuration
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Root.Theme.curveEffects
}
