#!/bin/sh
# Menu gráfico de inicialização do Orbe (rEFInd com o tema refind-orbe):
# fundo com o horizonte do orbe, ícones grandes (Orbe e Windows) e um halo de
# luz no escolhido. O Orbe abre direto o kernel da sua entrada do Limine; o
# Limine completo (snapshots, kernel LTS) fica no submenu do Orbe (tecla F2 ou
# Tab no ícone). O Limine continua instalado.
#   sudo sh ~/Orbe/boot/instalar-menu-grafico.sh
#   desfazer: sudo sh ~/Orbe/boot/desfazer-menu-grafico.sh
set -e
[ "$(id -u)" = 0 ] || { echo "Rode com sudo: sudo sh $0"; exit 1; }
HERE=$(dirname "$(readlink -f "$0")")
ESP=/boot
LCONF=$ESP/limine.conf
WIN_PART=eddd2416-c117-4fac-9124-b39a20a1c764   # partição EFI do Windows (nvme0n1p1)

[ -f "$LCONF" ] || { echo "Não achei $LCONF"; exit 1; }
command -v refind-install >/dev/null || pacman -S --needed --noconfirm refind

# Ordem de boot de agora, para o desfazer
mkdir -p $ESP/orbe
[ -f $ESP/orbe/bootorder.antes ] || efibootmgr | sed -n 's/^BootOrder: //p' > $ESP/orbe/bootorder.antes

# Kernel, initramfs e opções da 1ª entrada Linux do Limine (sem o "#hash" de
# verificação que o limine-entry-tool põe no fim dos caminhos)
eval "$(awk '
    inlinux && k && /^[[:space:]]*\// { done = 1 }
    /^[[:space:]]*protocol:[[:space:]]*linux/ { inlinux = 1 }
    inlinux && /^[[:space:]]*(kernel_)?path:/ && !k { sub(/^[^:]*:[[:space:]]*/, ""); sub(/^boot\(\):/, ""); sub(/#.*$/, ""); k = $0 }
    inlinux && /^[[:space:]]*module_path:/ && !done { sub(/^[^:]*:[[:space:]]*/, ""); sub(/^boot\(\):/, ""); sub(/#.*$/, ""); m = m (m ? " " : "") $0 }
    inlinux && /^[[:space:]]*(kernel_)?cmdline:/ && !c && !done { sub(/^[^:]*:[[:space:]]*/, ""); c = $0 }
    END { printf "KERNEL=%c%s%c\nMODULES=%c%s%c\nCMDLINE=%c%s%c\n", 39, k, 39, 39, m, 39, 39, c, 39 }
' "$LCONF")"
[ -n "$KERNEL" ] && [ -f "$ESP$KERNEL" ] || { echo "Não achei o kernel no limine.conf ($KERNEL)"; exit 1; }
[ -n "$CMDLINE" ] || { echo "Não achei as opções do kernel no limine.conf"; exit 1; }
echo "Kernel:  $KERNEL"
echo "Initrds: $MODULES"
echo "Opções:  $CMDLINE"

# rEFInd no ESP (cria a entrada na UEFI e a põe em primeiro)
[ -d $ESP/EFI/refind ] || refind-install
R=$ESP/EFI/refind
[ -f $R/refind.conf ] && [ ! -f $R/refind.conf.original ] && cp -p $R/refind.conf $R/refind.conf.original
rm -rf $R/themes/orbe
mkdir -p $R/themes
cp -r "$HERE/refind-orbe" $R/themes/orbe

{
cat <<CONF
# Menu de inicialização do Orbe (gerado por ~/Orbe/boot/instalar-menu-grafico.sh)
timeout 6
use_nvram false
resolution max
enable_mouse
scanfor manual
hideui hints,arrows,badges,singleuser,safemode,hwtest
showtools shutdown,reboot
banner themes/orbe/background.png
banner_scale fillscreen
selection_big themes/orbe/selection_big.png
selection_small themes/orbe/selection_small.png
icons_dir themes/orbe/icons
font themes/orbe/font.png
big_icon_size 176
small_icon_size 40
default_selection "Orbe"

menuentry "Orbe" {
    icon /EFI/refind/themes/orbe/icons/os_orbe.png
    ostype Linux
    graphics on
    loader $KERNEL
CONF
for m in $MODULES; do echo "    initrd $m"; done
cat <<CONF
    options "$CMDLINE"
    submenuentry "Menu completo (snapshots e kernel LTS)" {
        loader /EFI/limine/limine_x64.efi
        options ""
    }
}

menuentry "Windows" {
    icon /EFI/refind/themes/orbe/icons/os_win.png
    volume $WIN_PART
    loader \\EFI\\Microsoft\\Boot\\bootmgfw.efi
    graphics on
}
CONF
} > $R/refind.conf

# rEFInd em primeiro na ordem de boot
num=$(efibootmgr | awk '/rEFInd/ { sub(/^Boot/, "", $1); sub(/\*$/, "", $1); print $1; exit }')
if [ -n "$num" ]; then
    rest=$(efibootmgr | sed -n 's/^BootOrder: //p' | tr ',' '\n' | grep -v "^$num$" | paste -sd,)
    efibootmgr -q -o "$num${rest:+,$rest}"
fi
echo "Pronto. Reinicie para ver o menu novo."
