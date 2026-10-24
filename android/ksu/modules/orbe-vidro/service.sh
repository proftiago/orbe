#!/system/bin/sh
# Depois do boot: aplica a transparência e os cantos escolhidos
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 5
sh "${0%/*}/vidro.sh" aplicar
