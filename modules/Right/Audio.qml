import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

BarIcon {
    id: root
    readonly property var levelIcons: ["󰕿", "󰖀", "󰕾"]
    glyph: Services.AudioService.muted ? "󰝟"
        : levelIcons[Services.AudioService.volume >= 0.6 ? 2 : (Services.AudioService.volume >= 0.25 ? 1 : 0)]

    // Scrolling directly on the icon nudges volume without opening the panel.
    WheelHandler {
        onWheel: function (event) {
            Services.AudioService.setVolume(Services.AudioService.volume + (event.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }
}
