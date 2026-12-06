import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

BarIcon {
    id: root
    glyph: !Services.NetworkService.wifiEnabled ? "󰤮"
        : (Services.NetworkService.connected
            ? ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"][Services.NetworkService.signalLevel]
            : "󰤯")
    pulsing: Services.NetworkService.connecting
}
