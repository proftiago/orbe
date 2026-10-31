#!/system/bin/sh
# Orbe Noite: liga a economia de bateria e tira o 5G durante a noite.
# horario.txt: 1ª linha = hora de começar, 2ª = hora de terminar.
# Antes de mudar, guarda o estado (noite.estado) e de manhã devolve.
MOD=${0%/*}
EST=$MOD/noite.estado
NR=524288   # bit do 5G (NETWORK_TYPE_BITMASK_NR)

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
sleep 30

# Nomes que o "cmd phone" devolve -> máscara (bit = tipo de rede - 1)
mascara() {
    m=0
    for n in $(echo "$1" | tr '|' ' '); do
        case $n in
            GPRS) b=0;; EDGE) b=1;; UMTS) b=2;; CDMA) b=3;; EVDO_0) b=4;; EVDO_A) b=5;;
            1xRTT) b=6;; HSDPA) b=7;; HSUPA) b=8;; HSPA) b=9;; IDEN) b=10;; EVDO_B) b=11;;
            LTE) b=12;; EHRPD) b=13;; HSPA+) b=14;; GSM) b=15;; TD_SCDMA) b=16;; IWLAN) b=17;;
            LTE_CA) b=18;; NR) b=19;; *) continue;;
        esac
        m=$((m | (1 << b)))
    done
    echo $m
}
binario() { n=$1; s=""; while [ "$n" -gt 0 ]; do s=$((n % 2))$s; n=$((n / 2)); done; echo ${s:-0}; }

desc() { sed -i "s|^description=.*|description=$1|" "$MOD/module.prop"; }

entrar() {
    { echo "low_power=$(settings get global low_power)"
      for s in 0 1; do
          t=$(cmd phone get-allowed-network-types-for-users -s $s 2>/dev/null) || continue
          echo "rede$s=$(mascara "$t")"
      done; } > "$EST"
    settings put global low_power 1
    for s in 0 1; do
        m=$(sed -n "s/^rede$s=//p" "$EST"); [ -n "$m" ] || continue
        cmd phone set-allowed-network-types-for-users -s $s "$(binario $((m & ~NR)))" >/dev/null
    done
    desc "Modo noite desde $(date +%H:%M): economia de bateria e 4G. Termina às ${FIM}h."
}

sair() {
    [ -f "$EST" ] || return
    lp=$(sed -n 's/^low_power=//p' "$EST"); [ "$lp" = null ] && lp=0
    settings put global low_power "${lp:-0}"
    for s in 0 1; do
        m=$(sed -n "s/^rede$s=//p" "$EST"); [ -n "$m" ] || continue
        cmd phone set-allowed-network-types-for-users -s $s "$(binario $m)" >/dev/null
    done
    rm -f "$EST"
    desc "Dia: tudo normal. O modo noite começa às ${INI}h e termina às ${FIM}h."
}

while true; do
    INI=$(sed -n 1p "$MOD/horario.txt"); FIM=$(sed -n 2p "$MOD/horario.txt")
    h=$(date +%H); h=${h#0}
    if [ "$INI" -gt "$FIM" ]; then
        [ "$h" -ge "$INI" ] || [ "$h" -lt "$FIM" ] && noite=1 || noite=0
    else
        [ "$h" -ge "$INI" ] && [ "$h" -lt "$FIM" ] && noite=1 || noite=0
    fi
    if [ "$noite" = 1 ] && [ ! -f "$EST" ]; then entrar
    elif [ "$noite" = 0 ] && [ -f "$EST" ]; then sair
    elif [ "$noite" = 0 ]; then desc "Dia: tudo normal. O modo noite começa às ${INI}h e termina às ${FIM}h."
    fi
    sleep 60
done
