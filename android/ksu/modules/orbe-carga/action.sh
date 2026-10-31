#!/system/bin/sh
MOD=${0%/*}
if [ "$(cat "$MOD/modo.txt" 2>/dev/null)" = 100 ]; then
    echo 80 > "$MOD/modo.txt"; echo "Limite de 80% ligado."
else
    echo 100 > "$MOD/modo.txt"; echo "Carga liberada até 100% (até tocar de novo)."
fi
echo "Muda em até 30 segundos."
