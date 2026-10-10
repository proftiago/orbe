#!/system/bin/sh
# Botão "Ação": mostra se o bloqueio está ativo
mode=$(settings get global private_dns_mode); spec=$(settings get global private_dns_specifier)
if [ "$mode" = hostname ] && [ "$spec" = dns.adguard-dns.com ]; then
    echo "- Bloqueio ativo (DNS privado: $spec)"
else
    echo "! O DNS privado foi trocado ($mode $spec)."
    echo "  Reinicie o celular para o Orbe Bloqueio ligar de novo."
fi
