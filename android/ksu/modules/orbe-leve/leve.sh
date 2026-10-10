#!/system/bin/sh
# Orbe Leve: segura apps em segundo plano.
#   leve.sh aplicar           aplica a lista (/data/adb/orbe-leve/apps)
#   leve.sh ligar  PACOTE     põe na lista e restringe
#   leve.sh soltar PACOTE     tira da lista e devolve ao normal
#   leve.sh pesados           apps de usuário que mais gastaram CPU (JSON)
#   leve.sh apps              apps instalados pelo usuário + estado (JSON)
#
# "Segurar" = o Android não deixa o app rodar em segundo plano
# (RUN_ANY_IN_BACKGROUND=ignore) e o coloca no grupo "restrito" de uso.
# Notificações por push (FCM) de alta prioridade continuam chegando.
DIR=/data/adb/orbe-leve
LIST=$DIR/apps
mkdir -p "$DIR"; touch "$LIST"

restrict() {
    cmd appops set "$1" RUN_ANY_IN_BACKGROUND ignore 2>/dev/null
    am set-standby-bucket "$1" restricted 2>/dev/null
}
release() {
    cmd appops set "$1" RUN_ANY_IN_BACKGROUND allow 2>/dev/null
    am set-standby-bucket "$1" active 2>/dev/null
}

case "$1" in
    aplicar)
        while read -r p; do [ -n "$p" ] && restrict "$p"; done < "$LIST" ;;
    ligar)
        grep -qx "$2" "$LIST" || echo "$2" >> "$LIST"
        restrict "$2"; am kill "$2" 2>/dev/null; echo ok ;;
    soltar)
        grep -vx "$2" "$LIST" > "$LIST.tmp"; mv "$LIST.tmp" "$LIST"
        release "$2"; echo ok ;;
    pesados)
        # tempo de CPU (s) por app de usuário com processo rodando agora
        pm list packages -3 | sed 's/package://' > "$DIR/.users"
        ps -A -o NAME=,TIME= | awk '
            FNR == NR { ok[$1] = 1; next }
            { name = $1; sub(/:.*/, "", name); if (!(name in ok)) next
              split($2, t, ":"); s = t[1] * 3600 + t[2] * 60 + t[3]; cpu[name] += s }
            END { printf "["; f = 1
                  for (k in cpu) if (cpu[k] >= 1) { printf "%s{\"p\":\"%s\",\"s\":%d}", (f ? "" : ","), k, cpu[k]; f = 0 }
                  printf "]\n" }' "$DIR/.users" - ;;
    apps)
        printf "["; f=1
        for p in $(pm list packages -3 | sed 's/package://' | sort); do
            on=0; grep -qx "$p" "$LIST" && on=1
            [ $f = 1 ] || printf ","; f=0
            printf '{"p":"%s","on":%d}' "$p" $on
        done
        printf "]\n" ;;
esac
