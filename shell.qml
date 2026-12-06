//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import "."
import "./Services" as Services
import "./modules" as Modules

ShellRoot {
    // Instantiate your unified ScreenPicker & Recorder module
    // This activates both the "picker" and "recordercustom" IPC handlers
    Modules.ScreenPicker {}

    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            modelScreen: modelData
        }
    }

    // Lets window-manager keybinds drive the bar's panels directly
    IpcHandler {
        target: "panels"

        function openDashboard(): void { Services.EventBus.openHubPage("dashboard") }
        function openNotifications(): void { Services.EventBus.openHubPage("notifications") }
        function openMedia(): void { Services.EventBus.openHubPage("media") }
        function openSystem(): void { Services.EventBus.openHubPage("system") }
        function openWallpaper(): void { Services.EventBus.openHubPage("wallpaper") }
        function openCalendar(): void { Services.EventBus.openHubPage("calendar") }
        function openSearch(): void { Services.EventBus.openHubPage("search") }

        function toggleNetwork(): void { Services.EventBus.toggleSection("network") }
        function toggleBluetooth(): void { Services.EventBus.toggleSection("bluetooth") }
        function toggleAudio(): void { Services.EventBus.toggleSection("audio") }
        function toggleBrightness(): void { Services.EventBus.toggleSection("brightness") }
        function toggleBattery(): void { Services.EventBus.toggleSection("battery") }
        function toggleReminders(): void { Services.EventBus.toggleSection("clock") }

        // Hyprland-oriented controls. These are useful from binds and keep
        // compositor commands out of the visual components.
        function toggleScratchpad(): void { Services.HyprlandService.toggleSpecial("island") }
        function focusWorkspace(id: int): void { Services.HyprlandService.activate(id) }
    }
}
