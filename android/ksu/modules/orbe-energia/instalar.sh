#!/system/bin/sh
# Instala ou atualiza o app Energia que vem no módulo e dá a permissão de
# ler o histórico da bateria (DUMP). Não faz nada se já estiver em dia.
MOD=$(cd "$(dirname "$0")" && pwd)
quer=$(cat "$MOD/versao.txt")
tem=$(dumpsys package dev.orbe.energia 2>/dev/null | sed -n 's/.*versionCode=\([0-9]*\).*/\1/p' | head -1)
if [ -z "$tem" ] || [ "$tem" -lt "$quer" ]; then
    t=$(stat -c %s "$MOD/energia.apk")
    cat "$MOD/energia.apk" | pm install -r -S "$t" >/dev/null 2>&1 || exit 1
fi
pm grant dev.orbe.energia android.permission.DUMP 2>/dev/null
pm grant dev.orbe.energia android.permission.POST_NOTIFICATIONS 2>/dev/null
am start-foreground-service -n dev.orbe.energia/.Aviso >/dev/null 2>&1
exit 0
