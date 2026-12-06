import QtQuick
import "../../" as Root
import "../../Services" as Services
import "../../components"

BarIcon {
    id: root
    glyph: !Services.BluetoothService.powered ? "󰂲"
        : (Services.BluetoothService.connected ? "󰂱" : "󰂯")
    pulsing: Object.keys(Services.BluetoothService.busy).length > 0
}
