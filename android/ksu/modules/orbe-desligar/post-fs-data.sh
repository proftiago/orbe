#!/system/bin/sh
# Acrescenta shutdownanimation.zip em /product/media. O arquivo não existe na
# ROM e o overlayfs não monta aqui, então: a pasta media/ do módulo recebe a
# animação de boot e a pasta audio originais (bind) e passa por cima de
# /product/media inteira (rbind). O Orbe Pinguim e o Orbe Sons, que rodam
# depois, fazem os bind mounts deles por cima normalmente.
MOD=${0%/*}
M=$MOD/media
mkdir -p "$M/audio"; touch "$M/bootanimation.zip"
mount -o bind /product/media/audio "$M/audio" || exit 0
mount -o bind /product/media/bootanimation.zip "$M/bootanimation.zip"
mount -o rbind "$M" /product/media
