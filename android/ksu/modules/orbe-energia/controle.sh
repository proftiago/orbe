#!/system/bin/sh
# Controle de segundo plano do Orbe Energia. As escolhas ficam em
# /data/adb/orbe-energia/apps.conf (fora do módulo: atualizar não apaga),
# uma linha por app: "<pacote> <letras>". Cada letra é uma coisa bloqueada:
#   f  rodar escondido (RUN_ANY_IN_BACKGROUND)
#   j  tarefas agendadas (balde "restricted": no máximo 1x por dia)
#   w  manter o celular acordado (WAKE_LOCK)
#   a  alarmes exatos (SCHEDULE_EXACT_ALARM)
#   d  internet móvel escondida (restrict-background)
#   s  dormir: fechado à força N minutos depois que a tela apaga
#
#   controle.sh definir <pacote> <letras|->   muda um app ("-" = livre)
#   controle.sh aplicar                       reaplica todos (boot, a cada hora)
#   controle.sh dormir [agora]                fecha os apps com "s" ("agora" = pedido
#                                             no app: poupa o que está na tela)
DIR=/data/adb/orbe-energia
CONF=$DIR/apps.conf
mkdir -p "$DIR"
touch "$CONF"

op() { cmd appops set "$1" "$2" "$3" 2>/dev/null; }

aplicar_app() {
    p=$1; l=$2
    pm path "$p" >/dev/null 2>&1 || return
    case $l in *f*) op "$p" RUN_ANY_IN_BACKGROUND ignore ;; *) op "$p" RUN_ANY_IN_BACKGROUND allow ;; esac
    case $l in *w*) op "$p" WAKE_LOCK ignore ;; *) op "$p" WAKE_LOCK allow ;; esac
    case $l in *a*) op "$p" SCHEDULE_EXACT_ALARM ignore ;; *) op "$p" SCHEDULE_EXACT_ALARM default ;; esac
    case $l in
        *j*) [ "$(am get-standby-bucket "$p" 2>/dev/null)" = 45 ] || am set-standby-bucket "$p" restricted ;;
        *) [ "$(am get-standby-bucket "$p" 2>/dev/null)" = 45 ] && am set-standby-bucket "$p" active ;;
    esac
    uid=$(dumpsys package "$p" 2>/dev/null | grep -oE '(userId|appId)=[0-9]+' | head -1 | cut -d= -f2)
    if [ -n "$uid" ]; then
        case $l in
            *d*) cmd netpolicy add restrict-background-blacklist "$uid" 2>/dev/null ;;
            *) cmd netpolicy remove restrict-background-blacklist "$uid" 2>/dev/null ;;
        esac
    fi
}

case $1 in
    definir)
        p=$2; l=${3:--}
        [ -n "$p" ] || exit 1
        grep -v "^$p " "$CONF" > "$CONF.novo"
        [ "$l" = - ] || echo "$p $l" >> "$CONF.novo"
        mv "$CONF.novo" "$CONF"
        aplicar_app "$p" "$l"
        echo feito
        ;;
    aplicar)
        while read -r p l <&3; do
            [ -n "$p" ] && aplicar_app "$p" "$l"
        done 3< "$CONF"
        ;;
    dormir)
        topo=
        [ "$2" = agora ] && topo=$(dumpsys activity activities 2>/dev/null | sed -n 's/.*ResumedActivity: ActivityRecord{[^ ]* [^ ]* \([^/ ]*\)\/.*/\1/p' | head -1)
        n=0
        while read -r p l <&3; do
            case $l in *s*) ;; *) continue ;; esac
            [ "$p" = "$topo" ] && continue
            ps -A -o NAME= | grep -qE "^$p(:|\$)" || continue      # já está parado
            # Tocando música, navegando, enviando arquivo: deixa terminar
            dumpsys activity services "$p" 2>/dev/null | grep -q 'isForeground=true' && continue
            am force-stop "$p" && n=$((n + 1))
        done 3< "$CONF"
        echo "$(date '+%d/%m %H:%M') $n" > "$DIR/dormiu.txt"
        echo "$n"
        ;;
esac
exit 0
