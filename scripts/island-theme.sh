#!/usr/bin/env bash
# Wallpaper -> Island palette. See island-theme.py for what it writes.
# Usage: island-theme.sh /path/to/wallpaper
exec python3 -I "$(dirname "$(readlink -f "$0")")/island-theme.py" "$@"
