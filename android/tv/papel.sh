#!/usr/bin/env bash
# Manda o papel de parede atual do PC (desfocado aqui, para a TV não gastar memória)
# para a Orbe TV. A TV troca o fundo sozinha na próxima vez que a tela inicial aparecer.
#   ./papel.sh                 -> usa o papel de parede atual do PC
#   ./papel.sh foto.jpg        -> usa outra imagem
#   ./papel.sh --nitido        -> sem desfoque
set -eo pipefail
TV=${TV:-192.168.1.20:5555}
NITIDO=0; ARQ=""
for a in "$@"; do [ "$a" = --nitido ] && NITIDO=1 || ARQ="$a"; done
if [ -z "$ARQ" ]; then
    ARQ=$( (awww query 2>/dev/null || swww query 2>/dev/null) | sed -n 's/.*image: //p' | head -1)
    [ -n "$ARQ" ] || ARQ=$(readlink -f ~/Pictures/wallpapers/current)
fi
[ -f "$ARQ" ] || { echo "Imagem não encontrada: $ARQ"; exit 1; }
TMP=$(mktemp --suffix=.jpg)
if [ $NITIDO = 1 ]; then
    magick "$ARQ" -resize 1920x1080^ -gravity center -extent 1920x1080 -quality 88 "$TMP"
else
    # reduzir, desfocar e ampliar de novo = desfoque forte e rápido
    magick "$ARQ" -resize 640x360^ -gravity center -extent 640x360 -blur 0x14 -resize 1280x720 -quality 90 "$TMP"
fi
adb connect "$TV" >/dev/null
D=/sdcard/Android/data/dev.orbe.tv/files
adb -s "$TV" shell mkdir -p "$D"
adb -s "$TV" push "$TMP" "$D/papel.jpg" >/dev/null
rm -f "$TMP"
echo "Papel de parede enviado: $(basename "$ARQ")"
