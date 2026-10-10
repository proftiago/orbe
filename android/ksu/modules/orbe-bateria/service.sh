#!/system/bin/sh
# Começa o medidor depois que o Android terminar de ligar
MODDIR=${0%/*}
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 20
nohup sh "$MODDIR/orbe-bateria.sh" >/dev/null 2>&1 &
