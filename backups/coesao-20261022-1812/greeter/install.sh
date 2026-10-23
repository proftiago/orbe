#!/bin/sh
# Instala a tela de login (greetd + Quickshell, com Face ID) e a animação de
# boot "Orbe". Rodar com: sudo ~/.config/hypr/greeter/install.sh [--test]
#
#   --test  só abre o greeter no terminal virtual 7 para experimentar, sem
#           trocar o GDM (volte com Ctrl+Alt+F2 e rode: sudo systemctl stop greetd)
# Desfazer tudo: sudo ~/.config/hypr/greeter/uninstall.sh
set -e
[ "$(id -u)" = 0 ] || { echo "Rode com sudo."; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
user=${SUDO_USER:?rode com sudo a partir do seu usuário}
home=$(getent passwd "$user" | cut -d: -f6)
test=0; [ "$1" = "--test" ] && test=1

echo "==> greetd"
pacman -S --needed --noconfirm greetd

echo "==> arquivos do greeter em /etc/greetd"
install -d /etc/greetd
if [ -f /etc/greetd/config.toml ] && [ ! -f /etc/greetd/config.toml.bak ]; then
    cp /etc/greetd/config.toml /etc/greetd/config.toml.bak
fi
install -m644 "$here/config.toml" /etc/greetd/config.toml
[ $test = 1 ] && sed -i 's/^vt = 1/vt = 7/' /etc/greetd/config.toml
install -m644 "$here/hyprland.lua" /etc/greetd/hyprland.lua
rm -rf /etc/greetd/quickshell
cp -r "$here/quickshell" /etc/greetd/quickshell
chmod -R a+rX /etc/greetd

echo "==> PAM (rosto + senha)"
if [ -f /etc/pam.d/greetd ] && [ ! -f /etc/pam.d/greetd.bak ]; then
    cp /etc/pam.d/greetd /etc/pam.d/greetd.bak
fi
install -m644 "$here/pam-greetd" /etc/pam.d/greetd

echo "==> pasta compartilhada (wallpaper, cor, fonte)"
install -d -o "$user" -g greeter -m 755 /var/lib/hypr-greeter
sudo -u "$user" -H "$home/.config/hypr/scripts/greeter-sync"

echo "==> cursor para o greeter"
install -d /usr/local/share/icons
rm -rf /usr/local/share/icons/WhiteSur-cursors
cp -r "$home/.local/share/icons/WhiteSur-cursors" /usr/local/share/icons/
chmod -R a+rX /usr/local/share/icons/WhiteSur-cursors

if [ $test = 1 ]; then
    echo "==> teste: greeter no terminal 7 (Ctrl+Alt+F2 volta para a sua sessão)"
    systemctl start greetd
    exit 0
fi

echo "==> animação de boot (Orbe)"
rm -rf /usr/share/plymouth/themes/orbe
cp -r "$here/plymouth/orbe" /usr/share/plymouth/themes/orbe
chmod -R a+rX /usr/share/plymouth/themes/orbe
plymouth-set-default-theme -R orbe

echo "==> trocando GDM por greetd (vale a partir do próximo boot)"
systemctl disable gdm
systemctl enable greetd
echo "Pronto. Reinicie quando quiser."
