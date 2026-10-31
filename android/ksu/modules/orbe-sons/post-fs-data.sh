#!/system/bin/sh
# Troca os sons padrão da ROM pelos do módulo com bind mount, arquivo por
# arquivo (o KernelSU daqui não monta a pasta system/ dos módulos).
MOD=${0%/*}
cd "$MOD/audio" || exit 0
for f in */*.ogg; do
    alvo=/product/media/audio/$f
    [ -f "$alvo" ] && mount -o bind "$MOD/audio/$f" "$alvo"
done
