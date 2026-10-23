#!/bin/sh
# Volta para o GDM e para a animação de boot do CachyOS.
# Rodar com: sudo ~/.config/hypr/greeter/uninstall.sh
set -e
[ "$(id -u)" = 0 ] || { echo "Rode com sudo."; exit 1; }
systemctl disable greetd 2>/dev/null || true
systemctl enable gdm
if [ -f /etc/pam.d/greetd.bak ]; then
    cp /etc/pam.d/greetd.bak /etc/pam.d/greetd
fi
plymouth-set-default-theme -R cachyos-bootanimation
echo "Pronto: GDM e animação do CachyOS de volta no próximo boot."
