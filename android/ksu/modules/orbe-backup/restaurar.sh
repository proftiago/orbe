#!/system/bin/sh
# Restaura um app salvo pelo Orbe Backup (rodar como root):
#   sh /sdcard/Download/OrbeBackup/restaurar.sh com.whatsapp
# Usa o backup mais recente: instala os APKs (se faltar) e devolve os dados.
p=$1; B=/sdcard/Download/OrbeBackup/$p
[ -n "$p" ] && [ -d "$B" ] || { echo "uso: restaurar.sh <pacote>"; exit 1; }
d=$(ls -1d "$B"/*/ | sort -r | head -1)
if ! pm path "$p" >/dev/null 2>&1; then
    s=$(pm install-create -r | sed 's/.*\[\([0-9]*\)\].*/\1/')
    for a in "$d"*.apk; do pm install-write -S $(stat -c %s "$a") "$s" "$(basename "$a")" "$a" >/dev/null; done
    pm install-commit "$s"
fi
am force-stop "$p"
uid=$(stat -c %u /data/data/$p)
rm -rf /data/data/$p/*
tar -xzf "$d/dados.tar.gz" -C /data/data
chown -R $uid:$uid /data/data/$p
restorecon -R /data/data/$p
echo "Restaurado $p de $(basename "$d")"
