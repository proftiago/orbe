#!/system/bin/sh
# dns.txt = servidor de DNS privado (DNS-over-TLS) ou "desligado".
MOD=$(cd "$(dirname "$0")" && pwd)
d=$(cat "$MOD/dns.txt")
if [ "$d" = desligado ]; then
    settings put global private_dns_mode opportunistic
    settings delete global private_dns_specifier >/dev/null
    msg="Bloqueio desligado (DNS automático)"
else
    settings put global private_dns_mode hostname
    settings put global private_dns_specifier "$d"
    msg="Bloqueio de anúncios ligado ($d)"
fi
# Wi-Fi ruim (sem internet de verdade) -> usa os dados móveis
settings put global network_avoid_bad_wifi 1
sed -i "s|^description=.*|description=$msg. Wi-Fi ruim troca para os dados móveis. Ação = liga/desliga o bloqueio.|" "$MOD/module.prop"
echo "$msg"
