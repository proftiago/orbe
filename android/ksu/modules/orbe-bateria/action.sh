#!/system/bin/sh
# Botão "Ação": mostra o resumo atual
S=/data/adb/orbe-bateria/state.json
[ -f "$S" ] || { echo "Ainda medindo… volte em um minuto."; exit 0; }
v() { sed -n "s/.*\"$1\":\([-0-9]*\).*/\1/p" "$S" | head -1; }
hm() { echo "$(( $1 / 3600 ))h$(printf %02d $(( $1 % 3600 / 60 )))"; }
t=$(v temp); on=$(v on_s); off=$(v off_s); po=$(v on_p10); pf=$(v off_p10)
echo "Temperatura: $(( t / 10 )),$(( t % 10 ))°C · Bateria: $(v capacity)%"
echo "Tela ligada:    $(hm $on) · $(( po / 10 )),$(( po % 10 ))% gastos"
echo "Tela desligada: $(hm $off) · $(( pf / 10 )),$(( pf % 10 ))% gastos"
grep -q '"state":"charging"' "$S" && echo "(Carregando: os contadores recomeçam ao tirar da tomada.)"
