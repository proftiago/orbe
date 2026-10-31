#!/system/bin/sh
# No boot: reaplica (a ROM nova ou uma restauração apagam o tema).
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 15
sh "${0%/*}/icones.sh" >/dev/null
