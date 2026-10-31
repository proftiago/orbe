#!/system/bin/sh
MOD=$(cd "$(dirname "$0")" && pwd)
if [ "$(cat "$MOD/dns.txt")" = desligado ]; then echo dns.adguard-dns.com > "$MOD/dns.txt"
else echo desligado > "$MOD/dns.txt"; fi
sh "$MOD/rede.sh"
