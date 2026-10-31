#!/system/bin/sh
# Orbe Restrições: os apps de lista.txt não rodam escondidos (RUN_ANY_IN_BACKGROUND
# ignore + balde "restricted"). Roda no boot e repete a cada hora, para pegar
# apps que voltam depois (restauração do backup do Google, reinstalação).
# Desfazer: desativar o módulo e reiniciar (o uninstall.sh libera os apps).
MOD=${0%/*}
LOG=$MOD/registro.txt

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 60

aplicar() {
    n=0
    settings put global wifi_scan_always_enabled 0
    settings put global ble_scan_always_enabled 0
    while read -r p; do
        case "$p" in ''|'#'*) continue ;; esac
        pm path "$p" >/dev/null 2>&1 || continue
        if ! cmd appops get "$p" RUN_ANY_IN_BACKGROUND 2>/dev/null | grep -q ignore; then
            cmd appops set "$p" RUN_ANY_IN_BACKGROUND ignore
        fi
        [ "$(am get-standby-bucket "$p" 2>/dev/null)" = 45 ] || am set-standby-bucket "$p" restricted
        n=$((n + 1))
    done < "$MOD/lista.txt"
    echo "$(date '+%d/%m %H:%M') $n apps restritos" > "$LOG"
    sed -i "s|^description=.*|description=$n apps restritos em segundo plano (última vez: $(date '+%d/%m %H:%M')). Edite lista.txt no módulo para mudar.|" "$MOD/module.prop"
}

while true; do
    aplicar
    sleep 3600
done
