# Island

Island is a Quickshell bar and control center designed for Hyprland. It uses
Quickshell's native Hyprland IPC model for workspace/monitor state instead of
polling `hyprctl`; workspace occupancy and the scratchpad indicator update as
Hyprland emits events.

## Hyprland setup

Add the following to your main `~/.config/hypr/hyprland.conf` and reload
Hyprland:

```conf
source = ~/.config/quickshell/island/hyprland/island.conf
```

The included binds open Island pages, quick controls, and the screen picker.
They call the one `panels`/`picker` IPC endpoint provided by `shell.qml`, so
they work on every monitor. Change `$islandQs` in the included file to `qs` if
that is the name of your Quickshell executable.

## Run manually

```sh
quickshell -p ~/.config/quickshell/island
```

## Wallpaper theming

`~/.local/bin/wallpaper` calls `scripts/island-theme.sh <image>`, which runs
matugen (dark mode) and builds a black-based palette with accents from the
wallpaper. It updates the shell (`~/.local/state/quickshell/island/colors.json`,
live-reloaded by `Theme.qml`), Hyprland (`~/.config/hypr/scheme/current.lua`
plus live border colours via `hyprctl eval`), btop (`island.theme`) and
terminal colours (`~/.local/state/caelestia/sequences.txt`, pushed to open
terminals). Originals are backed up once to
`~/.local/state/quickshell/island/backups`; `scripts/island-theme-restore.sh`
puts them back.
