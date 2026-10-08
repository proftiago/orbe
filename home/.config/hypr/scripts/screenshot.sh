#!/usr/bin/env bash
# Captura de tela: "area" (seleciona região) ou "full" (tela inteira).
# Copia para a área de transferência e salva em ~/Pictures/Screenshots.
dir="$(xdg-user-dir PICTURES)/Screenshots"; mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
case "$1" in
    area) grim -g "$(slurp)" "$file" || exit 1 ;;
    *)    grim "$file" || exit 1 ;;
esac
wl-copy < "$file"
# Mensagens no idioma do sistema: msg "português" "english"
msg() { case "$(cat "$HOME/.config/orbe/lang" 2>/dev/null || printf %s "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}")" in pt*) printf '%s' "$1" ;; *) printf '%s' "$2" ;; esac; }
# Miniatura no canto + aviso na ilha; sem o Quickshell, notificação comum
if qs ipc show 2>/dev/null | grep -q "target shot"; then
    qs ipc call shot preview "$file"
else
    notify-send -i "$file" "$(msg "Captura salva" "Screenshot saved")" "$file"
fi
