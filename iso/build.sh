#!/usr/bin/env bash
# Monta a ISO do Orbe (sessão ao vivo com o Orbe completo).
#   iso/build.sh   ->  ~/.cache/orbe-iso/out/orbe-AAAA.MM.DD-x86_64.iso
# Usa os repositórios oficiais do Arch + os pacotes do Orbe montados por pkg/repo.sh.
# Precisa de sudo (o mkarchiso monta o sistema como root).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
W="${ORBE_ISO_DIR:-$HOME/.cache/orbe-iso}"

echo "==> Pacotes do Orbe"
"$REPO/pkg/repo.sh" >/dev/null

echo "==> Perfil"
rm -rf "$W/profile"; mkdir -p "$W"
cp -r "$HERE/profile" "$W/profile"
sed -i "s#@ORBE_REPO@#$REPO/pkg/out#" "$W/profile/pacman.conf"

echo "==> Montando a ISO (demora: baixa e comprime o sistema inteiro)"
sudo bash -c '
    set -e
    rm -rf "$1/work"
    mkarchiso -v -w "$1/work" -o "$1/out" "$1/profile"
    rm -rf "$1/work"
    chown -R "$2" "$1/out"
' _ "$W" "$(id -u):$(id -g)"
ls -lh "$W/out"
