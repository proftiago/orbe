#!/system/bin/sh
# Removido: todos os apps voltam ao normal
while read -r p; do
    [ -n "$p" ] || continue
    cmd appops set "$p" RUN_ANY_IN_BACKGROUND allow
    am set-standby-bucket "$p" active
done < /data/adb/orbe-leve/apps
rm -rf /data/adb/orbe-leve
