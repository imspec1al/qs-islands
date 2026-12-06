import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

BarIcon {
    id: root
    glyph: Services.BrightnessService.percent > 0.66 ? "󰃠" : (Services.BrightnessService.percent > 0.33 ? "󰃟" : "󰃞")
}
