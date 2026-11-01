#!/system/bin/sh
MOD=$(cd "$(dirname "$0")" && pwd)
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 10
sh "$MOD/instalar.sh"
sleep 50
sh "$MOD/controle.sh" aplicar

# Vigia a tela: apagada há N minutos (padrão 5, o app muda em
# /data/adb/orbe-energia/minutos) → os apps marcados para dormir são fechados,
# uma vez por apagada. Com o celular dormindo o laço também para, então não gasta.
apagada=0; feito=0; voltas=0
while true; do
    sleep 60
    if dumpsys power 2>/dev/null | grep -q 'mWakefulness=Awake'; then
        apagada=0; feito=0
    else
        apagada=$((apagada + 1))
        min=$(cat /data/adb/orbe-energia/minutos 2>/dev/null || echo 5)
        if [ "$feito" = 0 ] && [ "$apagada" -ge "${min:-5}" ]; then
            sh "$MOD/controle.sh" dormir >/dev/null
            feito=1
        fi
    fi
    # De hora em hora reaplica tudo (apps reinstalados, backup do Google)
    voltas=$((voltas + 1))
    [ $((voltas % 60)) = 0 ] && sh "$MOD/controle.sh" aplicar
done
