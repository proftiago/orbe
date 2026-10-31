#!/system/bin/sh
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sh "${0%/*}/rede.sh" >/dev/null
