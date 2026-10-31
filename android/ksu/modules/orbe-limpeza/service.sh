#!/system/bin/sh
MOD=$(cd "$(dirname "$0")" && pwd)
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
while true; do
    if [ "$(date +%u%H)" = 704 ] && [ "$(cat "$MOD/.ultima" 2>/dev/null)" != "$(date +%F)" ]; then
        date +%F > "$MOD/.ultima"
        sh "$MOD/limpar.sh" >/dev/null 2>&1
    fi
    sleep 600
done
