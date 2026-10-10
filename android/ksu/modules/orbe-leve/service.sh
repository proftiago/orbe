#!/system/bin/sh
# Reaplica a lista depois de ligar e a cada 6 h (o Android às vezes reavalia os grupos)
MODDIR=${0%/*}
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 30
while true; do
    sh "$MODDIR/leve.sh" aplicar
    sleep 21600
done
