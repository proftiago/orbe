#!/bin/sh
# Volta a barra ao jeito anterior a este ajuste:
# ilha nas duas telas, painéis sempre na memória, desfoque ligado.
# Uso: ~/.config/quickshell/backup-barra-ilha/restaurar.sh
set -eu
HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
QS="$HOME/.config/quickshell"
HY="$HOME/.config/hypr/modules"
PREFS="$HOME/.local/state/quickshell/by-shell/8f38f132ddc6799598436b56c332df0a/prefs.json"

cp -a "$HERE/bar/." "$QS/bar/"
rm -f "$QS/bar/PanelHost.qml"
cp -a "$HERE/ShellState.qml" "$QS/services/ShellState.qml"
cp -a "$HERE/Laptop.qml" "$QS/services/Laptop.qml"
cp -a "$HERE/GameMode.qml" "$QS/services/GameMode.qml"
cp -a "$HERE/WorkspaceDots.qml" "$QS/workspaces/WorkspaceDots.qml"
cp -a "$HERE/SettingsApp.qml" "$QS/settings/SettingsApp.qml"
cp -a "$HERE/looks.lua" "$HY/looks.lua"
cp -a "$HERE/settings.json" "$HY/settings.json"
cp -a "$HERE/settings.lua" "$HY/settings.lua"
cp -a "$HERE/prefs.json" "$PREFS"

hyprctl reload
"$HOME/.config/hypr/scripts/orbe-shell" --restart
echo "Barra anterior restaurada."
