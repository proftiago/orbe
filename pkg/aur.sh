#!/usr/bin/env bash
# Compila pacotes do AUR que o Orbe usa num chroot limpo do Arch (devtools) e
# põe em pkg/out, para entrarem no repositório [orbe] (pkg/repo.sh).
#   pkg/aur.sh [pacote…]      (padrão: a lista abaixo)
# A receita de cada um é baixada do AUR na versão fixada em AUR_PINS (o commit
# do AUR), para o build não mudar sozinho. Precisa de sudo (o chroot roda como root).
set -euo pipefail
cd "$(dirname "$0")"
# pacote → commit do AUR (atualizar à mão depois de conferir a receita nova)
declare -A AUR_PINS=(
    [howdy-next]=HEAD
)
pkgs=("${@:-${!AUR_PINS[@]}}")
CHROOT="${ORBE_CHROOT:-$HOME/.cache/orbe-chroot}"
mkdir -p out aur
if [ ! -d "$CHROOT/root" ]; then
    echo "==> Criando o chroot limpo do Arch em $CHROOT"
    mkdir -p "$CHROOT"
    sudo mkarchroot -C /usr/share/devtools/pacman.conf.d/extra.conf -M /usr/share/devtools/makepkg.conf.d/x86_64.conf "$CHROOT/root" base-devel
fi
sudo arch-nspawn -C /usr/share/devtools/pacman.conf.d/extra.conf "$CHROOT/root" pacman -Syu --noconfirm >/dev/null
for p in "${pkgs[@]}"; do
    echo "==> $p"
    rm -rf "aur/$p"
    git clone -q "https://aur.archlinux.org/$p.git" "aur/$p"
    [ "${AUR_PINS[$p]:-HEAD}" = HEAD ] || git -C "aur/$p" checkout -q "${AUR_PINS[$p]}"
    git -C "aur/$p" log -1 --format='    receita do AUR: %h (%cs)'
    (cd "aur/$p" && makechrootpkg -c -r "$CHROOT")
    rm -f out/"$p"-[0-9]*.pkg.tar.zst                 # versão anterior
    rm -f aur/"$p"/*-debug-*.pkg.tar.zst          # símbolos de depuração: fora do repositório
    mv aur/"$p"/*.pkg.tar.zst out/
done
ls -1 out
