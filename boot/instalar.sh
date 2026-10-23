#!/bin/sh
# Visual do Orbe no menu de inicialização (Limine): papel de parede com o orbe,
# cores do tema, título "orbe" e sem a ajuda de teclas no topo.
#   sudo sh ~/Orbe/boot/instalar.sh      (desfazer: sudo sh ~/Orbe/boot/desfazer.sh)
# Só mexe nas opções globais do topo do /boot/limine.conf; as entradas (Orbe,
# Windows, snapshots) ficam como estão. Guarda uma cópia antes.
set -e
[ "$(id -u)" = 0 ] || { echo "Rode com sudo: sudo sh $0"; exit 1; }
HERE=$(dirname "$(readlink -f "$0")")
CONF=/boot/limine.conf
[ -f "$CONF" ] || { echo "Não achei $CONF"; exit 1; }
[ -f "$CONF.antes-visual-orbe" ] || cp -p "$CONF" "$CONF.antes-visual-orbe"
mkdir -p /boot/orbe
cp "$HERE/limine-orbe.png" /boot/orbe/limine-orbe.png

KEYS='wallpaper|wallpaper_style|backdrop|interface_branding|interface_branding_colou?r|interface_help_hidden|interface_help_colou?r|term_background|term_foreground|term_background_bright|term_foreground_bright|term_palette|term_palette_bright|term_margin|term_margin_gradient'
tmp=$(mktemp)
{
cat <<'BLOCK'
# >>> Orbe: visual do menu de inicialização (~/Orbe/boot)
wallpaper: boot():/orbe/limine-orbe.png
wallpaper_style: stretched
interface_branding: orbe
interface_branding_colour: 7aa2f7
interface_help_hidden: yes
term_background: ff000000
term_foreground: a9b1d6
term_foreground_bright: ffffff
term_background_bright: 24283b
term_palette: 15161d;f7768e;9ece6a;e0af68;7aa2f7;bb9af7;7dcfff;a9b1d6
term_palette_bright: 414868;f7768e;9ece6a;e0af68;7aa2f7;bb9af7;7dcfff;c0caf5
term_margin: 140
term_margin_gradient: 0
# <<< Orbe
BLOCK
# Tira o bloco antigo e as mesmas opções soltas no topo (antes da 1ª entrada)
awk -v keys="^($KEYS):" '
    /^# >>> Orbe: visual/ { skip = 1; next }
    /^# <<< Orbe/ { skip = 0; next }
    skip { next }
    /^[[:space:]]*\// { entries = 1 }
    !entries && $0 ~ keys { next }
    { print }
' "$CONF"
} > "$tmp"
cat "$tmp" > "$CONF"
rm -f "$tmp"
echo "Pronto. Reinicie para ver o menu novo."
