#!/system/bin/sh
# Botão "Ação": passa para o próximo estilo e aplica na hora.
MOD=$(cd "$(dirname "$0")" && pwd)
LISTA="rounded circular filled kai sam victor original"
atual=$(cat "$MOD/pacote.txt"); prox=""; achou=0
for f in $LISTA $LISTA; do
    [ "$achou" = 1 ] && { prox=$f; break; }
    [ "$f" = "$atual" ] && achou=1
done
echo "${prox:-rounded}" > "$MOD/pacote.txt"
sh "$MOD/icones.sh"
