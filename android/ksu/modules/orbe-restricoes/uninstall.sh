#!/system/bin/sh
# Ao remover o módulo: devolve os apps da lista ao normal.
MOD=${0%/*}
while read -r p; do
    case "$p" in ''|'#'*) continue ;; esac
    cmd appops set "$p" RUN_ANY_IN_BACKGROUND allow 2>/dev/null
    am set-standby-bucket "$p" active 2>/dev/null
done < "$MOD/lista.txt"
