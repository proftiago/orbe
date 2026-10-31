#!/system/bin/sh
# Limpa só o que é descartável: cache dos apps (o Android recria), miniaturas
# e temporários. Não mexe em fotos, downloads nem dados dos apps.
MOD=$(cd "$(dirname "$0")" && pwd)
livre() { df /data | awk 'NR==2 {print $4}'; }
antes=$(livre)
pm trim-caches 999G >/dev/null 2>&1
rm -rf /data/media/0/Android/data/*/cache/* 2>/dev/null
rm -rf /data/media/0/DCIM/.thumbnails/* /data/media/0/Pictures/.thumbnails/* 2>/dev/null
rm -rf /data/local/tmp/* /data/anr/* /data/tombstones/* 2>/dev/null
depois=$(livre)
mb=$(( (depois - antes) / 1024 )); [ "$mb" -lt 0 ] && mb=0
gb=$(( depois / 1024 / 1024 ))
sed -i "s|^description=.*|description=Última limpeza: $(date '+%d/%m %H:%M'), liberou ${mb} MB ($gb GB livres). Domingo às 4h sozinho. Ação = limpar agora.|" "$MOD/module.prop"
echo "Liberou ${mb} MB. Livre agora: ${gb} GB."
