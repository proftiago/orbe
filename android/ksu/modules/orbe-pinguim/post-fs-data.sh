#!/system/bin/sh
# Põe a animação do módulo por cima da original com um bind mount, no começo
# do boot (antes da animação aparecer). Não depende do KernelSU montar a
# pasta system/ do módulo. Desativar/remover o módulo = volta a da ROM.
MOD=${0%/*}
for alvo in /product/media/bootanimation.zip /system/media/bootanimation.zip; do
    [ -f "$alvo" ] && mount -o bind "$MOD/bootanimation.zip" "$alvo"
done
