#!/usr/bin/env bash
# Instala os módulos no celular pelo cabo (precisa: Depuração USB ligada e
# root liberado para o "Shell" no app do KernelSU).
#   ./install.sh out/orbe-volume-1.0.zip [...]
set -e
adb get-state >/dev/null 2>&1 || { echo "Celular não encontrado: ligue a Depuração USB e aceite o aviso."; exit 1; }
for z in "$@"; do
    n=$(basename "$z")
    adb push "$z" "/data/local/tmp/$n" >/dev/null
    adb shell su -c "ksud module install /data/local/tmp/$n" && adb shell rm -f "/data/local/tmp/$n"
done
echo "Pronto. Reinicie o celular para os módulos valerem."
