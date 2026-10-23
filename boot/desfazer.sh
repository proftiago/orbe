#!/bin/sh
# Volta o menu de inicialização (Limine) para como estava antes do visual do Orbe.
#   sudo sh ~/Orbe/boot/desfazer.sh
set -e
[ "$(id -u)" = 0 ] || { echo "Rode com sudo: sudo sh $0"; exit 1; }
CONF=/boot/limine.conf
[ -f "$CONF.antes-visual-orbe" ] || { echo "Não há cópia para voltar."; exit 1; }
cp -p "$CONF.antes-visual-orbe" "$CONF"
echo "Menu de inicialização restaurado."
