#!/system/bin/sh
# Orbe Aula: quando um app de aula (apps.txt) fica na tela, guarda o estado,
# liga o "não perturbe" (prioridades), trava o brilho no valor atual e avisa
# o Orbe Frio (arquivo /data/adb/orbe-aula.ativa) para frear mais cedo.
# Sai 2 minutos depois que o app deixou a tela.
MOD=$(cd "$(dirname "$0")" && pwd)
EST=$MOD/aula.estado
FLAG=/data/adb/orbe-aula.ativa
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
desc() { sed -i "s|^description=.*|description=$1|" "$MOD/module.prop"; }

na_tela() {
    topo=$(dumpsys activity activities 2>/dev/null | grep -m1 -E "topResumedActivity|mResumedActivity" | sed -E 's/.* ([a-zA-Z0-9_.]+)\/.*/\1/')
    grep -v '^#' "$MOD/apps.txt" | grep -qx "$topo" && echo "$topo"
}

entrar() {
    { echo "zen=$(settings get global zen_mode)"
      echo "modo=$(settings get system screen_brightness_mode)"; } > "$EST"
    cmd notification set_dnd priority >/dev/null 2>&1 || settings put global zen_mode 1
    settings put system screen_brightness_mode 0
    touch "$FLAG"
    desc "Modo aula desde $(date +%H:%M) ($1). Não perturbe, brilho travado, Frio mais cedo."
}

sair() {
    z=$(sed -n 's/^zen=//p' "$EST"); m=$(sed -n 's/^modo=//p' "$EST")
    if [ "${z:-0}" = 0 ]; then cmd notification set_dnd off >/dev/null 2>&1 || settings put global zen_mode 0; fi
    settings put system screen_brightness_mode "${m:-1}"
    rm -f "$EST" "$FLAG"
    desc "Pronto para a próxima aula. Ativa sozinho com Meet, Zoom ou Teams na tela."
}

[ -f "$EST" ] && sair      # sobrou de antes de um reinício
fora=0
while true; do
    app=$(na_tela)
    if [ -n "$app" ]; then
        fora=0
        [ -f "$EST" ] || entrar "$app"
    elif [ -f "$EST" ]; then
        fora=$((fora + 1))
        [ "$fora" -ge 8 ] && { sair; fora=0; }
    fi
    sleep 15
done
