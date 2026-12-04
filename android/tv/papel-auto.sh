#!/usr/bin/env bash
# Vigia o papel de parede do PC e manda para a Orbe TV quando ele muda.
# Roda como serviço do usuário (orbe-tv-papel.service). Se a TV estiver
# desligada, tenta de novo a cada ciclo até conseguir.
AQUI=$(dirname "$(readlink -f "$0")")
ESTADO=${XDG_STATE_HOME:-$HOME/.local/state}/orbe/tv-papel
mkdir -p "$(dirname "$ESTADO")"
atual() {
    { awww query 2>/dev/null || swww query 2>/dev/null; } | sed -n 's/.*image: //p' | head -1
}
while true; do
    img=$(atual)
    if [ -n "$img" ] && [ -f "$img" ]; then
        assinatura="$img|$(stat -c %Y "$img")"
        if [ "$assinatura" != "$(cat "$ESTADO" 2>/dev/null)" ]; then
            # a TV só responde se estiver ligada e na mesma rede
            if timeout 3 bash -c "</dev/tcp/${TV_IP:-192.168.1.20}/5555" 2>/dev/null; then
                if timeout 60 "$AQUI/papel.sh" "$img" >/dev/null 2>&1; then
                    echo "$assinatura" > "$ESTADO"
                    echo "enviado: $img"
                fi
            fi
        fi
    fi
    sleep 20
done
