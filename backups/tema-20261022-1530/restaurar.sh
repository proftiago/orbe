#!/bin/sh
# Volta o visual do Orbe para como estava antes do tema Grafite (22/10/2026 15:30):
# shell, Hyprland, kitty, Neovim, GTK/Qt, preferências, papel de parede e fonte.
#   sh ~/Orbe/backups/tema-20261022-1530/restaurar.sh
set -e
B=$(dirname "$(readlink -f "$0")")
cd "$HOME"
tar xzf "$B/visual.tar.gz"
# Papel de parede e fonte dos apps
wall=$(cat "$B/wallpaper.txt")
[ -f "$wall" ] && "$HOME/.config/hypr/scripts/set-wallpaper" "$wall" || true
gsettings set org.gnome.desktop.interface font-name "$(sed -n 2p "$B/gsettings.txt" | tr -d "'")"
gsettings set org.gnome.desktop.interface document-font-name "$(sed -n 2p "$B/gsettings.txt" | tr -d "'")" || true
# Cores do kitty, GTK, Qt, Neovim e bordas do tema antigo
set -- $(cat "$HOME/.cache/orbe-theme.last")
"$HOME/.config/hypr/scripts/orbe-theme" "$1" "$2" --force || true
# Hyprland (cantos, espaços, bordas) e a interface
hyprctl reload >/dev/null
hyprctl eval 'ORBE_DISPLAY("extend")' >/dev/null 2>&1 || true
"$HOME/.config/hypr/scripts/orbe-shell" --restart >/dev/null 2>&1 &
echo "Visual antigo restaurado."
