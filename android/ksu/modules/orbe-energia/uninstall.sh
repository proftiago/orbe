#!/system/bin/sh
# Remover o módulo libera os apps controlados e remove o app junto.
MOD=$(cd "$(dirname "$0")" && pwd)
while read -r p l <&3; do
    [ -n "$p" ] && sh "$MOD/controle.sh" definir "$p" - >/dev/null
done 3< /data/adb/orbe-energia/apps.conf
rm -rf /data/adb/orbe-energia
pm uninstall dev.orbe.energia >/dev/null 2>&1
