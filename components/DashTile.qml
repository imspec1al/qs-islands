import QtQuick
import "../" as Root

// Soft surface used by dashboard tiles. `progress` (0..1) drives a small
// fade-and-rise entrance.
Rectangle {
    id: tile
    property real progress: 1
    radius: Root.Theme.compactRadius
    color: Root.Theme.surface
    border.width: 1
    border.color: Root.Theme.border
    opacity: progress
    transform: Translate { y: (1 - tile.progress) * 10 }
}
