import QtQuick
import "../" as Root

// One animation type for the whole shell. Pick a `kind` instead of
// hand-writing duration/easing everywhere:
//   "spatial"      size/position, slight spring overshoot (default)
//   "spatialFast"  small things: toggles, knobs, icons
//   "spatialSlow"  big surfaces (hub, pill expansion)
//   "effects"      opacity / colour-like values, no overshoot
//   "emphasized"   decisive, front-loaded ease-out
NumberAnimation {
    property string kind: "spatial"

    duration: {
        switch (kind) {
        case "spatialFast": return Root.Theme.spatialFastDuration
        case "spatialSlow": return Root.Theme.spatialSlowDuration
        case "effects": return Root.Theme.effectsDuration
        case "emphasized": return Root.Theme.normalDuration + 60
        default: return Root.Theme.spatialDuration
        }
    }
    easing.type: Easing.BezierSpline
    easing.bezierCurve: {
        switch (kind) {
        case "spatialFast": return Root.Theme.curveSpatialFast
        case "spatialSlow": return Root.Theme.curveSpatialSlow
        case "effects": return Root.Theme.curveEffects
        case "emphasized": return Root.Theme.curveEmphasized
        default: return Root.Theme.curveSpatial
        }
    }
}
