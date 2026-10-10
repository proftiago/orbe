#!/system/bin/sh
# Removido: volta o DNS privado que estava antes do módulo
MODDIR=${0%/*}
read mode spec < "$MODDIR/antes" 2>/dev/null
case "$mode" in
    hostname) settings put global private_dns_specifier "$spec"; settings put global private_dns_mode hostname ;;
    off) settings put global private_dns_mode off ;;
    *) settings put global private_dns_mode opportunistic ;;
esac
