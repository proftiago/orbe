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
#   WALLHAVEN_COLORS      cores do filtro do Wallhaven, separadas por espaço (padrão: as do
#                         tema do Orbe em uso, "wallColors" em quickshell/services/themes.json)
#   WALLHAVEN_THEME       tema do Orbe cujas cores valem (padrão: o tema em uso)
#   WALLHAVEN_ANY_COLOR   qualquer valor: busca sem o filtro de cor
#   WALLHAVEN_FAST        qualquer valor: aplica a primeira imagem (sem os testes de profundidade)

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

# Cores do tema do Orbe em uso: a busca só traz imagens nesses tons (uma
# delas sorteada a cada busca)
theme="${WALLHAVEN_THEME:-$(jq -r '.theme // "noir"' "$HOME"/.local/state/quickshell/by-shell/*/prefs.json 2>/dev/null | head -1)}"
colors="${WALLHAVEN_COLORS:-$(jq -r --arg t "${theme:-noir}" '.themes[$t].wallColors // [] | join(" ")' \
    "${QS_CONFIG_PATH:-$HOME/.config/quickshell}/services/themes.json" 2>/dev/null)}"
# Cores aceitas como dominantes na imagem (o filtro do site aceita qualquer
# imagem que tenha um pouco da cor; aqui fica só a que é nessas cores)
match="${WALLHAVEN_COLORS:-$(jq -r --arg t "${theme:-noir}" '.themes[$t].wallMatch // .themes[$t].wallColors // [] | join(" ")' \
    "${QS_CONFIG_PATH:-$HOME/.config/quickshell}/services/themes.json" 2>/dev/null)}"
[[ -n "${WALLHAVEN_ANY_COLOR:-}" ]] && colors="" && match=""
read -ra color_list <<< "$colors"
color=""
(( ${#color_list[@]} )) && color=${color_list[$((RANDOM % ${#color_list[@]}))]}
keep="${WALLHAVEN_KEEP:-20}"

# Mensagens no idioma do sistema: msg "português" "english"
msg() { case "$(cat "$HOME/.config/orbe/lang" 2>/dev/null || printf %s "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}")" in pt*) printf '%s' "$1" ;; *) printf '%s' "$2" ;; esac; }
notify() { notify-send -a Wallhaven "$@" || true; }

mkdir -p "$dir"

# Efeito profundidade ligado (Estilo) e sem tema pedido: testa até 3 imagens e
# fica com a primeira em que o personagem passa atrás do relógio sem esconder a
# hora (como o wallpaper do dia). Cada teste leva uns segundos.
depth_on=$(jq -r '.depth // true' "$HOME"/.local/state/quickshell/by-shell/*/wallday.json 2>/dev/null | head -1)
# WALLHAVEN_FAST (troca de tema): aplica a primeira, sem testar (o set-wallpaper
# ainda faz o recorte da profundidade depois, em segundo plano)
if [[ -z "${WALLHAVEN_NO_APPLY:-}${WALLHAVEN_FAST:-}" && -z "${1:-}${WALLHAVEN_QUERY:-}" && "$depth_on" != "false" && -x "$(dirname "$0")/orbe-depth" ]]; then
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
[[ -n "$color" ]] && args+=(--data-urlencode "colors=$color")
[[ -n "${WALLHAVEN_API_KEY:-}" ]] && args+=(--data-urlencode "apikey=$WALLHAVEN_API_KEY")

# Nota de cada imagem pelas cores dominantes (o Wallhaven lista da mais para a
# menos presente): cor do tema soma, cor de fora tira, cinza/preto/branco não
# contam (no Noir contam a favor). Fica entre as que têm só cores do tema ou
# neutras nas 2 principais; sem filtro de cor, qualquer uma.
# Dos resultados, um ao acaso (a lista vem sempre na mesma ordem).
pick='
  ($match | split(" ") | map(select(. != ""))) as $m
  | ["000000","424153","999999","cccccc","ffffff"] as $n
  | ($m | index("ffffff") != null) as $noir
  | def ok($c): ($m | index($c)) != null or ($n | index($c)) != null;
    def score: [.colors[:5] | to_entries[] | (5 - .key) as $w | (.value | ltrimstr("#")) as $c
                | if ($m | index($c)) != null then $w elif ($n | index($c)) != null then 0 else -$w end] | add // 0;
    def top($k): [.colors[:$k][] | ltrimstr("#")];
    def themed($k): any(top($k)[]; ($m | index(.)) != null);
    .data
  | if ($m | length) == 0 then .
    elif $noir then map(select(top(3) | all(ok(.))))
    else
      # 1º: a cor principal é do tema; 2º: cor do tema entre as 3 principais
      (map(select(themed(1) and (top(2) | all(ok(.)))))) as $a
      | if ($a | length) > 0 then $a else map(select(themed(3) and (top(2) | all(ok(.))) and score > 0)) end
    end
  | if length > 0 then .[$r % length].path else empty end'
search() { curl "${args[@]}" "$@" "$api" | jq -r --argjson r "$RANDOM" --arg match "$match" "$pick"; }
if [[ -n "$query" ]]; then
    url=$(search --data-urlencode "q=$query") || { notify -u critical "$(msg "Falha ao consultar o Wallhaven" "Couldn't reach Wallhaven")"; exit 1; }
    # Nada desse anime/HQ nas cores do tema: fica só com a cor (sem tema pedido à mão)
    if [[ -z "$url" && -n "$color" && -z "${1:-}${WALLHAVEN_QUERY:-}" ]]; then
        query=""
        url=$(search) || true
        [[ -z "$url" ]] && url=$(search --data-urlencode "page=2") || true
    fi
else
    url=$(search) || { notify -u critical "$(msg "Falha ao consultar o Wallhaven" "Couldn't reach Wallhaven")"; exit 1; }
fi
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
