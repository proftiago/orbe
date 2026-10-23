#!/bin/sh
# Volta o boot para o Limine (o menu de antes). O rEFInd fica instalado, só
# deixa de abrir primeiro.
#   sudo sh ~/Orbe/boot/desfazer-menu-grafico.sh
set -e
[ "$(id -u)" = 0 ] || { echo "Rode com sudo: sudo sh $0"; exit 1; }
if [ -s /boot/orbe/bootorder.antes ]; then
    efibootmgr -q -o "$(cat /boot/orbe/bootorder.antes)"
else
    lim=$(efibootmgr | awk '/Limine/ { sub(/^Boot/, "", $1); sub(/\*$/, "", $1); print $1; exit }')
    rest=$(efibootmgr | sed -n 's/^BootOrder: //p' | tr ',' '\n' | grep -v "^$lim$" | paste -sd,)
    efibootmgr -q -o "$lim${rest:+,$rest}"
fi
efibootmgr | sed -n 's/^BootOrder: /Ordem de boot: /p'
echo "Pronto: o Limine volta a abrir primeiro."
