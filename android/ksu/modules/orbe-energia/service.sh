#!/system/bin/sh
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 10
sh "$(cd "$(dirname "$0")" && pwd)/instalar.sh"
