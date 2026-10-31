#!/system/bin/sh
# Orbe Carga: segura a bateria entre 75% e 80% quando está no carregador.
# Usa o primeiro controle que existir no kernel (o mesmo que os apps de
# "limite de carga" usam). O celular segue ligado na tomada, só não carrega.
MOD=${0%/*}
PS=/sys/class/power_supply/battery
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
for i in $(seq 1 60); do [ -d /sdcard/Download ] && break; sleep 5; done
NO=""; PARA=""; CARREGA=""
for c in "$PS/input_suspend:1:0" "$PS/charging_enabled:0:1" "$PS/battery_charging_enabled:0:1" \
         "/sys/class/qcom-battery/input_suspend:1:0"; do
    f=${c%%:*}; r=${c#*:}
    [ -w "$f" ] && { NO=$f; PARA=${r%%:*}; CARREGA=${r#*:}; break; }
done
desc() { sed -i "s|^description=.*|description=$1|" "$MOD/module.prop"; }
# Diagnóstico para o Tiago/Claude: controles de carga que existem neste kernel.
{ date; for f in /sys/class/power_supply/*/* /sys/class/qcom-battery/*; do
      case "${f##*/}" in *suspend*|*charg*enable*|*charge_control*|*night*|*limit*|*stop*|capacity|status)
          echo "$f = $(cat "$f" 2>/dev/null)";; esac
  done; echo "escolhido: $NO"; } > /sdcard/Download/OrbeModulos/carga-diagnostico.txt 2>/dev/null
if [ -z "$NO" ]; then
    desc "Este kernel não tem controle de carga conhecido: o módulo não faz nada."
    exit 0
fi
echo "$CARREGA" > "$NO"
parado=0
while true; do
    modo=$(cat "$MOD/modo.txt" 2>/dev/null || echo 80)
    cap=$(cat $PS/capacity)
    if [ "$modo" = 100 ]; then
        [ "$parado" = 1 ] && { echo "$CARREGA" > "$NO"; parado=0; }
        desc "Carga liberada até 100% ($cap% agora). Toque em Ação para voltar ao limite de 80%."
    elif [ "$cap" -ge 80 ] && [ "$parado" = 0 ]; then
        echo "$PARA" > "$NO"; parado=1
        desc "Limite de 80%: parou de carregar em $cap% às $(date +%H:%M). Volta a carregar em 75%. Ação = liberar 100%."
    elif [ "$cap" -le 75 ] && [ "$parado" = 1 ]; then
        echo "$CARREGA" > "$NO"; parado=0
        desc "Limite de 80%: carregando ($cap%). Para em 80%. Ação = liberar 100%."
    elif [ "$parado" = 0 ]; then
        desc "Limite de 80% ativo ($cap% agora). Para em 80%, volta em 75%. Ação = liberar 100%."
    fi
    sleep 30
done
