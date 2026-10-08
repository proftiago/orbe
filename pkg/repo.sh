#!/usr/bin/env bash
# Monta o repositório pacman [orbe] em pkg/out (pacotes + índice orbe.db).
#   pkg/repo.sh            monta os pacotes e o índice
# Para publicar: enviar pkg/out/* para um lugar público (ex.: GitHub Releases)
# e, nas máquinas, acrescentar ao /etc/pacman.conf:
#   [orbe]
#   SigLevel = Optional TrustAll      (até os pacotes serem assinados)
#   Server = <endereço da pasta publicada>
set -euo pipefail
cd "$(dirname "$0")"
rm -f out/orbe-*.pkg.tar.zst  # só a versão nova entra no índice (os do AUR ficam: pkg/aur.sh)
./build.sh >/dev/null
cd out
rm -f orbe.db* orbe.files*
repo-add -q orbe.db.tar.zst ./*.pkg.tar.zst
ls -1
