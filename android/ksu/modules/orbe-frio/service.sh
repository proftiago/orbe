#!/system/bin/sh
# Orbe Frio: limita a frequência máxima dos núcleos grandes quando a bateria
# esquenta (chamada de vídeo no 5G, jogo, sol), antes do controle do sistema,
# que só age com a carcaça acima de 52 °C. Só desfaz o que ele mesmo mudou:
# se outro serviço (thermal-engine) alterar o limite, não sobrescreve.
#   nível 0: normal   (< 39 °C para voltar)
#   nível 1: morno    (>= 41 °C)
#   nível 2: quente   (>= 45 °C)
MOD=${0%/*}
CPU=/sys/devices/system/cpu/cpufreq
# política: limite no nível 1 / no nível 2 (kHz)
LIMITES="policy2:2438400:1920000 policy5:2208000:1824000 policy7:2400000:1920000"
NOMES="normal morno quente"

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done

temp() {
    t=$(cat /sys/class/power_supply/battery/temp 2>/dev/null)   # décimos de °C
    [ -n "$t" ] && echo $((t / 10)) || echo 0
}

nivel=0
aplicar() {
    novo=$1
    for item in $LIMITES; do
        pol=${item%%:*}; resto=${item#*:}
        n1=${resto%%:*}; n2=${resto#*:}
        f=$CPU/$pol/scaling_max_freq
        guardado=$MOD/.antes-$pol
        if [ "$novo" = 0 ]; then
            # Só volta se o limite atual ainda for o que este módulo pôs.
            [ -f "$guardado" ] || continue
            [ "$(cat $f)" = "$(cat $MOD/.meu-$pol 2>/dev/null)" ] && cat "$guardado" > "$f"
            rm -f "$guardado" "$MOD/.meu-$pol"
        else
            [ "$novo" = 1 ] && alvo=$n1 || alvo=$n2
            [ -f "$guardado" ] || cat "$f" > "$guardado"
            atual=$(cat $f)
            # Nunca sobe acima do que já está (respeita o thermal-engine).
            if [ "$atual" -gt "$alvo" ] || [ "$atual" = "$(cat $MOD/.meu-$pol 2>/dev/null)" ]; then
                echo "$alvo" > "$f"
                echo "$alvo" > "$MOD/.meu-$pol"
            fi
        fi
    done
    nivel=$novo
    nome=$(echo $NOMES | cut -d' ' -f$((novo + 1)))
    sed -i "s|^description=.*|description=Agora: $nome ($(temp) °C desde $(date '+%H:%M')). Limita os núcleos rápidos acima de 41 °C e mais acima de 45 °C; volta abaixo de 39 °C.|" "$MOD/module.prop"
}

aplicar 0
while true; do
    t=$(temp)
    # Orbe Aula ativo: freia 3 °C mais cedo
    [ -f /data/adb/orbe-aula.ativa ] && t=$((t + 3))
    if [ "$t" -ge 45 ]; then quer=2
    elif [ "$t" -ge 41 ]; then quer=$(( nivel == 2 && t >= 43 ? 2 : 1 ))
    elif [ "$t" -lt 39 ]; then quer=0
    else quer=$nivel
    fi
    [ "$quer" != "$nivel" ] && aplicar "$quer"
    sleep 10
done
