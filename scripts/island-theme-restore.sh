#!/usr/bin/env bash
# Put back the files Island's theming overwrote (copied aside on first run).
set -e
B="$HOME/.local/state/quickshell/island/backups"
[ -d "$B" ] || { echo "no backups found in $B"; exit 1; }
for f in "$B"/*; do
    dest="/$(basename "$f" | sed 's/__/\//g')"
    cp -v "$f" "$dest"
done
pkill -USR2 -x btop 2>/dev/null || true
echo "restored. Run 'hyprctl reload' to apply the restored Hyprland colours."
