#!/system/bin/sh
# Liga o DNS privado da AdGuard (bloqueia anúncios no servidor, sem custo de
# CPU no celular). Guarda o DNS que estava antes para voltar ao remover.
MODDIR=${0%/*}
HOST=dns.adguard-dns.com
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
if [ ! -f "$MODDIR/antes" ]; then
    echo "$(settings get global private_dns_mode) $(settings get global private_dns_specifier)" > "$MODDIR/antes"
fi
settings put global private_dns_specifier "$HOST"
settings put global private_dns_mode hostname
