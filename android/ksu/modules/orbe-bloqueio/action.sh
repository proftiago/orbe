#!/system/bin/sh
# Botão "Ação" no KernelSU: baixa a lista mais recente de bloqueio
MODDIR=${0%/*}
URL="https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
BB=/data/adb/ksu/bin/busybox
TMP=/data/local/tmp/orbe-hosts.$$
echo "- Baixando a lista de bloqueio…"
if command -v curl >/dev/null 2>&1; then
    curl -fsSL -o "$TMP" "$URL"
else
    $BB wget -q -O "$TMP" "$URL"
fi
if [ ! -s "$TMP" ] || ! grep -q '^0\.0\.0\.0 ' "$TMP"; then
    echo "! Não consegui baixar. Confira a internet e tente de novo."
    rm -f "$TMP"; exit 1
fi
{ echo "127.0.0.1 localhost"; echo "::1 localhost"; grep '^0\.0\.0\.0 ' "$TMP"; } > "$MODDIR/system/etc/hosts"
chmod 0644 "$MODDIR/system/etc/hosts"
rm -f "$TMP"
echo "- $(grep -c '^0\.0\.0\.0 ' "$MODDIR/system/etc/hosts") endereços bloqueados"
echo "- Reinicie o celular para usar a lista nova."
