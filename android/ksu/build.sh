#!/usr/bin/env bash
# Monta os módulos do KernelSU em out/<id>-<versão>.zip
#   ./build.sh            todos
#   ./build.sh orbe-volume
set -e
cd "$(dirname "$0")"
mkdir -p out
for d in modules/${1:-*}/; do
    id=$(basename "$d")
    ver=$(sed -n 's/^version=//p' "$d/module.prop")
    # O bloqueio leva a lista de hosts mais recente no próprio zip
    if [ "$id" = orbe-bloqueio ]; then
        tmp=$(mktemp)
        curl -fsSL https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts -o "$tmp"
        { echo "127.0.0.1 localhost"; echo "::1 localhost"; grep '^0\.0\.0\.0 ' "$tmp"; } > "$d/system/etc/hosts"
        rm -f "$tmp"
    fi
    mkdir -p "$d/META-INF/com/google/android"
    printf '#!/sbin/sh\n# instalado pelo KernelSU\n' > "$d/META-INF/com/google/android/update-binary"
    echo '#MAGISK' > "$d/META-INF/com/google/android/updater-script"
    rm -f "out/$id-$ver.zip"
    python3 - "$d" "out/$id-$ver.zip" <<'PY'
import os, sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for root, _, files in os.walk(src):
        for f in files:
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, src))
PY
    echo "out/$id-$ver.zip"
done
