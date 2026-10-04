#!/usr/bin/env bash
# Debloat do Orbe (04/10/2026), com o que foi escolhido:
#   restos e caches, área de trabalho GNOME, apps que o Orbe substitui,
#   terminais e papéis extras, Brave/Zen/Firefox, Steam/Lutris/Wine.
# Já protegidos (marcados como "manter"): zenity, 7zip, python-numpy,
# python-dateutil, python-requests e adw-gtk-theme (tema GTK atual).
# Ponto de restauração do Timeshift: "antes do debloat (04/10)".
set -euo pipefail

want=(cmake go qt6-webengine
  gnome-shell gdm gnome-control-center gnome-tweaks gnome-power-manager cachyos-gnome-settings gnome-backgrounds mousetweaks malcontent sushi orca
  papers loupe gnome-calculator simple-scan resources system-config-printer rofi mako hyprpaper shelly cachyos-packageinstaller cachyos-hello baobab glances
  alacritty ptyxis cachyos-wallpapers
  brave-origin-bin zen-browser-bin firefox
  steam lutris wine mangohud cachyos-gaming-meta cachyos-gaming-applications)
pk=(); for p in "${want[@]}"; do pacman -Qq "$p" &>/dev/null && pk+=("$p"); done

antes=$(df -B1M --output=avail / | tail -1)
echo "==> Removendo ${#pk[@]} programas (e o que só eles usavam)…"
sudo pacman -Rs "${pk[@]}"

echo "==> Limpando caches…"
sudo paccache -rk1                 # guarda só a versão atual de cada pacote
sudo paccache -ruk0                # pacotes que nem estão mais instalados
rm -rf "$HOME/.cache/yay" "$HOME/.cache/go-build" "$HOME/.cache/uv" \
       "$HOME/.cache/zen" "$HOME/.cache/mozilla" "$HOME/.cache/BraveSoftware"

depois=$(df -B1M --output=avail / | tail -1)
echo "==> Pronto. Espaço liberado: $(( (depois - antes) / 1024 )) GB"
