#!/system/bin/sh
# Orbe Bateria: medidor em segundo plano.
#
# A cada 30 s lê a bateria e soma o tempo e a carga gasta no estado da tela
# (ligada = uso ativo, desligada = idle). O tempo vem do relógio (date), então
# o período em que o celular dorme também conta para "tela desligada".
# Ao ligar o carregador, a sessão atual vai para o histórico e tudo zera; a
# contagem recomeça quando o carregador sai.
#
# Estado: /data/adb/orbe-bateria/state.json · histórico: history.jsonl (uma sessão por linha)
MODDIR=${0%/*}
DIR=/data/adb/orbe-bateria
PS=/sys/class/power_supply/battery
INTERVAL=60
mkdir -p "$DIR"
echo $$ > "$DIR/pid"

rd() { cat "$1" 2>/dev/null || echo "$2"; }

is_plugged() {
    case "$(rd $PS/status)" in Charging|Full) return 0 ;; esac
    for f in /sys/class/power_supply/usb/online /sys/class/power_supply/ac/online \
             /sys/class/power_supply/wireless/online /sys/class/power_supply/dc/online; do
        [ "$(rd $f 0)" = 1 ] && return 0
    done
    return 1
}

screen_on() {
    dumpsys power 2>/dev/null | grep -q 'mWakefulness=Awake'
}

# Capacidade total em µAh (para converter a carga gasta em %)
FULL=$(rd $PS/charge_full 0)
[ "$FULL" -gt 0 ] 2>/dev/null || FULL=$(rd $PS/charge_full_design 0)

# ---------- estado salvo (sobrevive a reinícios) ----------
on_s=0; off_s=0; on_uah=0; off_uah=0; on_pct=0; off_pct=0
start=$(date +%s); start_cap=$(rd $PS/capacity 0)
tmin=999; tmax=0; was_plugged=0
[ -f "$DIR/vars" ] && . "$DIR/vars"

save_vars() {
    cat > "$DIR/vars.tmp" <<V
on_s=$on_s
off_s=$off_s
on_uah=$on_uah
off_uah=$off_uah
on_pct=$on_pct
off_pct=$off_pct
start=$start
start_cap=$start_cap
tmin=$tmin
tmax=$tmax
was_plugged=$was_plugged
V
    mv "$DIR/vars.tmp" "$DIR/vars"
}

hm() { echo "$(( $1 / 3600 ))h$(printf %02d $(( $1 % 3600 / 60 )))"; }

# % gasto (com uma casa decimal, em décimos) a partir de µAh, ou da queda de %
pct10() {
    if [ "$FULL" -gt 0 ] 2>/dev/null; then echo $(( $1 * 1000 / FULL )); else echo $(( $2 * 10 )); fi
}

push_history() {
    [ $((on_s + off_s)) -lt 300 ] && return        # sessões curtas não interessam
    entry="{\"start\":$start,\"end\":$(date +%s),\"on_s\":$on_s,\"off_s\":$off_s,\"on_p10\":$(pct10 $on_uah $on_pct),\"off_p10\":$(pct10 $off_uah $off_pct),\"start_cap\":$start_cap,\"end_cap\":$cap,\"tmin\":$tmin,\"tmax\":$tmax}"
    # uma sessão por linha, as 20 mais recentes primeiro
    { echo "$entry"; head -n 19 "$DIR/history.jsonl" 2>/dev/null; } > "$DIR/history.tmp"
    mv "$DIR/history.tmp" "$DIR/history.jsonl"
}

last=$(date +%s)
prev_cc=$(rd $PS/charge_counter -1)
prev_cap=$(rd $PS/capacity 0)
prev_on=0; screen_on && prev_on=1

while true; do
    sleep $INTERVAL
    now=$(date +%s)
    dt=$(( now - last )); [ $dt -lt 0 ] && dt=0
    cc=$(rd $PS/charge_counter -1)
    cap=$(rd $PS/capacity 0)
    temp=$(rd $PS/temp 0)                 # décimos de °C
    cur=$(rd $PS/current_now 0)           # µA (o sinal varia por aparelho)
    volt=$(rd $PS/voltage_now 0)
    on=0; screen_on && on=1

    if is_plugged; then
        if [ "$was_plugged" = 0 ]; then
            push_history
            on_s=0; off_s=0; on_uah=0; off_uah=0; on_pct=0; off_pct=0
            tmin=999; tmax=0
        fi
        was_plugged=1
        start=$now; start_cap=$cap
        state=charging
    else
        if [ "$was_plugged" = 1 ]; then
            start=$now; start_cap=$cap
            was_plugged=0
        else
            # o intervalo pertence ao estado da tela no começo dele
            used=0
            [ "$prev_cc" -ge 0 ] && [ "$cc" -ge 0 ] && used=$(( prev_cc - cc ))
            [ $used -lt 0 ] && used=0
            dp=$(( prev_cap - cap )); [ $dp -lt 0 ] && dp=0
            if [ $prev_on = 1 ]; then
                on_s=$(( on_s + dt )); on_uah=$(( on_uah + used )); on_pct=$(( on_pct + dp ))
            else
                off_s=$(( off_s + dt )); off_uah=$(( off_uah + used )); off_pct=$(( off_pct + dp ))
            fi
        fi
        state=discharging
        [ "$temp" -lt "$tmin" ] && tmin=$temp
        [ "$temp" -gt "$tmax" ] && tmax=$temp
    fi

    on_p10=$(pct10 $on_uah $on_pct)
    off_p10=$(pct10 $off_uah $off_pct)
    cat > "$DIR/state.json.tmp" <<J
{"time":$now,"state":"$state","capacity":$cap,"temp":$temp,"current":$cur,"voltage":$volt,
"screen":$on,"start":$start,"start_cap":$start_cap,"on_s":$on_s,"off_s":$off_s,
"on_p10":$on_p10,"off_p10":$off_p10,"tmin":$tmin,"tmax":$tmax,"full":$FULL,"interval":$INTERVAL}
J
    mv "$DIR/state.json.tmp" "$DIR/state.json"
    save_vars

    # Resumo na lista de módulos do KernelSU
    t="$(( temp / 10 )),$(( temp % 10 ))°C"
    if [ "$state" = charging ]; then
        desc="🔌 Carregando · $cap% · $t · Os contadores recomeçam quando tirar da tomada."
    else
        desc="🌡 $t · $cap% · Tela ligada $(hm $on_s) ($(( on_p10 / 10 )),$(( on_p10 % 10 ))%) · Tela desligada $(hm $off_s) ($(( off_p10 / 10 )),$(( off_p10 % 10 ))%)"
    fi
    sed -i "s|^description=.*|description=$desc|" "$MODDIR/module.prop"

    # Ponte com o notebook (Orbe): só se a chave foi combinada e o app está instalado.
    # Tela ligada: a cada minuto; desligada: a cada 10 (economiza bateria).
    KEY=$(cat "$DIR/celular.key" 2>/dev/null)
    if [ -n "$KEY" ]; then
        tick=$(( ${tick:-0} + 1 ))
        if [ "$on" = 1 ] || [ $(( tick % 10 )) = 0 ] || [ "$state" != "${last_state:-}" ]; then
            am broadcast -a dev.orbe.ESTADO -n dev.orbe.pastas/.EstadoReceiver \
                --es j "$(tr -d '\n' < "$DIR/state.json")" --es k "$KEY" >/dev/null 2>&1 &
        fi
        last_state=$state
    fi

    last=$now; prev_cc=$cc; prev_cap=$cap; prev_on=$on
done
