#!/usr/bin/env bash
# Monta os pacotes do Orbe a partir deste repositório: pkg/out/*.pkg.tar.zst
#   pkg/build.sh
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p out
for p in orbe-shell orbe-session orbe-base; do
    (cd "$p" && PKGDEST="$PWD/../out" makepkg -f --nodeps --clean --cleanbuild >/dev/null)
    echo "montado: $p"
done
ls -1 out
