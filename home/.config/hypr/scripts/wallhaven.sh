#!/usr/bin/env bash
# Baixa um papel de parede aleatório do Wallhaven e aplica (awww, com transição).
# Uso: wallhaven.sh [termo de busca]
#   Sem argumento, usa $WALLHAVEN_QUERY; sem ele, sorteia um tema de anime/HQ da
#   lista abaixo e escolhe entre os mais favoritados do Wallhaven (bom para
#   compartilhar a tela na aula: nada de imagem aleatória).
#
# Configuração (variáveis de ambiente opcionais):
#   WALLHAVEN_QUERY       termo de busca, ex.: "nature" ou "landscape"
#   WALLHAVEN_CATEGORIES  general/anime/people em bits (padrão: 010 = anime, ou 110
#                         com um tema de HQ, que no Wallhaven fica em "general")
#   WALLHAVEN_PURITY      sfw/sketchy/nsfw em bits  (padrão 100 = só SFW)
#   WALLHAVEN_API_KEY     necessária apenas para purity sketchy/nsfw
#   WALLHAVEN_KEEP        quantos papéis de parede manter no disco (padrão 20)
#   WALLHAVEN_NO_APPLY    só baixa e imprime o caminho (não aplica)
#   WALLHAVEN_SORTING     random/favorites/toplist (padrão: favorites sem tema, random com tema)

set -euo pipefail

pics="$(xdg-user-dir PICTURES)"
dir="$pics/wallpapers/wallhaven"
current="$pics/wallpapers/current"
query="${1:-${WALLHAVEN_QUERY:-}}"
# Animes e HQs (gosto do Tiago): sem tema pedido, sorteia
comics=("calvin and hobbes" "comics" "comic art" "Marvel Comics" "DC Comics" "Spider-Man" "Batman")
anime=("Studio Ghibli" "One Piece" "Naruto" "Dragon Ball" "Demon Slayer" "Jujutsu Kaisen" "Attack on Titan"
       "One-Punch Man" "Cowboy Bebop" "Your Name" "Makoto Shinkai" "landscape" "city" "scenery")
sorting=random
pick_anime=0
if [[ -z "$query" ]]; then
    n=$(( ${#comics[@]} + ${#anime[@]} )); k=$((RANDOM % n))
    if [ $k -lt ${#comics[@]} ]; then query=${comics[$k]}; else query=${anime[$((k - ${#comics[@]}))]}; pick_anime=1; fi
    sorting=favorites
fi
sorting="${WALLHAVEN_SORTING:-$sorting}"   # o wallpaper do dia pede "favorites" com tema
# Temas de anime só na categoria anime; HQs ficam em "general" no Wallhaven
if [ $pick_anime -eq 1 ]; then categories="${WALLHAVEN_CATEGORIES:-010}"; else categories="${WALLHAVEN_CATEGORIES:-110}"; fi
purity="${WALLHAVEN_PURITY:-100}"
keep="${WALLHAVEN_KEEP:-20}"

# Mensagens no idioma do sistema: msg "português" "english"
msg() { case "${LC_ALL:-${LC_MESSAGES:-$LANG}}" in pt*) printf '%s' "$1" ;; *) printf '%s' "$2" ;; esac; }
notify() { notify-send -a Wallhaven "$@" || true; }

mkdir -p "$dir"

# Efeito profundidade ligado (Estilo) e sem tema pedido: testa até 3 imagens e
# fica com a primeira em que o personagem passa atrás do relógio sem esconder a
# hora (como o wallpaper do dia). Cada teste leva uns segundos.
depth_on=$(jq -r '.depth // true' "$HOME"/.local/state/quickshell/by-shell/*/wallday.json 2>/dev/null | head -1)
if [[ -z "${WALLHAVEN_NO_APPLY:-}" && -z "${1:-}${WALLHAVEN_QUERY:-}" && "$depth_on" != "false" && -x "$(dirname "$0")/orbe-depth" ]]; then
    best=""
    for _ in 1 2 3; do
        f=$(WALLHAVEN_NO_APPLY=1 "$0" 2>/dev/null | tail -n1)
        [[ -f "$f" ]] || continue
        [[ -n "$best" && "$best" != "$f" ]] && rm -f "$best"
        best=$f
        "$(dirname "$0")/orbe-depth" "$f" 2>/dev/null | grep -q '"good": true' && break
    done
    [[ -n "$best" ]] || exit 1
    "$(dirname "$0")/set-wallpaper" "$best"
    ls -1t "$dir"/wallhaven-* 2>/dev/null | tail -n +"$((keep + 1))" | xargs -r rm -f
    qs ipc call theme refresh >/dev/null 2>&1 || true
    notify -i "$best" "$(msg "Papel de parede aplicado" "Wallpaper applied")" "$(basename "$best")"
    exit 0
fi

# Resolução mínima = resolução do monitor em foco
res=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | "\(.width)x\(.height)"')
[[ -z "$res" || "$res" == "nullxnull" ]] && res="1920x1080"

api="https://wallhaven.cc/api/v1/search"
args=(-G -s -f -m 15
    --data-urlencode "sorting=$sorting"
    --data-urlencode "categories=$categories"
    --data-urlencode "purity=$purity"
    --data-urlencode "atleast=$res"
    --data-urlencode "ratios=16x9,16x10")
[[ -n "$query" ]] && args+=(--data-urlencode "q=$query")
[[ -n "${WALLHAVEN_API_KEY:-}" ]] && args+=(--data-urlencode "apikey=$WALLHAVEN_API_KEY")

# Dos mais favoritados, um ao acaso (a lista vem sempre na mesma ordem)
url=$(curl "${args[@]}" "$api" | jq -r --argjson r "$RANDOM" '.data as $d | if ($d | length) > 0 then $d[$r % ($d | length)].path else empty end') || {
    notify -u critical "$(msg "Falha ao consultar o Wallhaven" "Couldn't reach Wallhaven")"; exit 1; }
[[ -z "$url" ]] && { notify "$(msg "Nenhum papel de parede encontrado" "No wallpaper found")" "${query:-$(msg "sem filtro" "no filter")}"; exit 1; }

file="$dir/$(basename "$url")"
if [[ ! -f "$file" ]]; then
    curl -s -f -m 60 -o "$file.part" "$url" || { rm -f "$file.part"; notify -u critical "$(msg "Falha no download" "Download failed")"; exit 1; }
    mv "$file.part" "$file"
fi

# Só baixar (o wallpaper do dia escolhe antes de aplicar): imprime o caminho
if [[ -n "${WALLHAVEN_NO_APPLY:-}" ]]; then echo "$file"; exit 0; fi

# Aplica em todos os monitores e guarda como "atual" para o próximo login
"$(dirname "$0")/set-wallpaper" "$file"

# Limpa os mais antigos, mantendo os $keep mais recentes
ls -1t "$dir"/wallhaven-* 2>/dev/null | tail -n +"$((keep + 1))" | xargs -r rm -f

# Recalcula as cores do wallpaper na barra (Quickshell), se estiver rodando
qs ipc call theme refresh >/dev/null 2>&1 || true

notify -i "$file" "$(msg "Papel de parede aplicado" "Wallpaper applied")" "$(basename "$file")"
