#!/system/bin/sh
# Roda o backup uma vez por dia, às 3h.
MOD=${0%/*}
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
while true; do
    if [ "$(date +%H)" = 03 ] && [ "$(cat "$MOD/.ultimo" 2>/dev/null)" != "$(date +%F)" ]; then
        date +%F > "$MOD/.ultimo"
        sh "$MOD/backup.sh" >/dev/null 2>&1
    fi
    sleep 300
done
