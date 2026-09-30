#!/usr/bin/env bash
# Baixa um papel de parede aleatório do Wallhaven e aplica (awww, com transição).
# Uso: wallhaven.sh [termo de busca]
#   Sem argumento, usa $WALLHAVEN_QUERY (ou nenhum filtro).
#
# Configuração (variáveis de ambiente opcionais):
#   WALLHAVEN_QUERY       termo de busca, ex.: "nature" ou "landscape"
#   WALLHAVEN_CATEGORIES  general/anime/people em bits (padrão 100 = só general)
#   WALLHAVEN_PURITY      sfw/sketchy/nsfw em bits  (padrão 100 = só SFW)
#   WALLHAVEN_API_KEY     necessária apenas para purity sketchy/nsfw
#   WALLHAVEN_KEEP        quantos papéis de parede manter no disco (padrão 20)
#   WALLHAVEN_NO_APPLY    só baixa e imprime o caminho (não aplica)

set -euo pipefail

pics="$(xdg-user-dir PICTURES)"
dir="$pics/wallpapers/wallhaven"
current="$pics/wallpapers/current"
query="${1:-${WALLHAVEN_QUERY:-}}"
categories="${WALLHAVEN_CATEGORIES:-100}"
purity="${WALLHAVEN_PURITY:-100}"
keep="${WALLHAVEN_KEEP:-20}"

# Mensagens no idioma do sistema: msg "português" "english"
msg() { case "${LC_ALL:-${LC_MESSAGES:-$LANG}}" in pt*) printf '%s' "$1" ;; *) printf '%s' "$2" ;; esac; }
notify() { notify-send -a Wallhaven "$@" || true; }

mkdir -p "$dir"

# Resolução mínima = resolução do monitor em foco
res=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | "\(.width)x\(.height)"')
[[ -z "$res" || "$res" == "nullxnull" ]] && res="1920x1080"

api="https://wallhaven.cc/api/v1/search"
args=(-G -s -f -m 15
    --data-urlencode "sorting=random"
    --data-urlencode "categories=$categories"
    --data-urlencode "purity=$purity"
    --data-urlencode "atleast=$res"
    --data-urlencode "ratios=16x9,16x10")
[[ -n "$query" ]] && args+=(--data-urlencode "q=$query")
[[ -n "${WALLHAVEN_API_KEY:-}" ]] && args+=(--data-urlencode "apikey=$WALLHAVEN_API_KEY")

url=$(curl "${args[@]}" "$api" | jq -r '.data[0].path // empty') || {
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
