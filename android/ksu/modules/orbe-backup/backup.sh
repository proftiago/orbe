#!/system/bin/sh
# Salva, para cada app da lista: os APKs e os dados (/data/data, sem cache)
# em /sdcard/Download/OrbeBackup/<app>/<data>. Mantém os 2 mais recentes.
# Restaurar (depois de trocar de ROM): restaurar.sh <app> no mesmo lugar.
MOD=${0%/*}
DEST=/sdcard/Download/OrbeBackup
dia=$(date +%Y-%m-%d_%H%M)
mkdir -p "$DEST"
cp "$MOD/restaurar.sh" "$DEST/restaurar.sh"
ok=0; falhou=""
while read -r p; do
    case "$p" in ''|'#'*) continue ;; esac
    caminhos=$(pm path "$p" 2>/dev/null | sed 's/^package://')
    [ -n "$caminhos" ] || { falhou="$falhou $p"; continue; }
    d=$DEST/$p/$dia; mkdir -p "$d"
    for a in $caminhos; do cp "$a" "$d/"; done
    tar -czf "$d/dados.tar.gz" -C /data/data --exclude="$p/cache" --exclude="$p/code_cache" "$p" 2>/dev/null \
        && ok=$((ok + 1)) || falhou="$falhou $p"
    # só os 2 backups mais novos de cada app
    ls -1d "$DEST/$p"/*/ 2>/dev/null | sort -r | tail -n +3 | while read -r velho; do rm -rf "$velho"; done
done < "$MOD/lista.txt"
msg="Último backup: $(date '+%d/%m %H:%M'), $ok apps"
[ -n "$falhou" ] && msg="$msg (falhou:$falhou)"
sed -i "s|^description=.*|description=$msg. Todo dia às 3h em Download/OrbeBackup. Ação = backup agora.|" "$MOD/module.prop"
echo "$msg"
