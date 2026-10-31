#!/system/bin/sh
# Botão "Ação": passa para a próxima fonte. Vale depois de reiniciar.
MOD=${0%/*}
LISTA="Rubik Montserrat SpaceGrotesk Comfortaa Original"
atual=$(cat "$MOD/escolha.txt" 2>/dev/null); prox=""; achou=0
for f in $LISTA $LISTA; do
    [ "$achou" = 1 ] && { prox=$f; break; }
    [ "$f" = "$atual" ] && achou=1
done
[ -n "$prox" ] || prox=Rubik
echo "$prox" > "$MOD/escolha.txt"
nome=$(echo "$prox" | sed 's/SpaceGrotesk/Space Grotesk/')
sed -i "s|^description=.*|description=Fonte do sistema: $nome. Toque em Ação para trocar (Rubik, Montserrat, Space Grotesk, Comfortaa, Original) e reinicie.|" "$MOD/module.prop"
echo "Próxima fonte: $nome"
echo "Reinicie o celular para aplicar."
