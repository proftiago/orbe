#!/system/bin/sh
# Orbe Vidro: aplica a escolha salva (transparência e cantos) sem reiniciar.
#   vidro.sh nivel leve|medio|forte|nenhum   cantos on|off   colunas 2|3|4   altura normal|baixa|alta
#   vidro.sh icones normal|grandes   qqs 4|6|8   aplicar   estado
CFG=/data/adb/orbe-vidro.conf
[ -f "$CFG" ] || printf 'nivel=medio\ncantos=off\n' > "$CFG"
get() { sed -n "s/^$1=//p" "$CFG"; }
set_() { sed -i "/^$1=/d" "$CFG"; echo "$1=$2" >> "$CFG"; }
aplicar() {
    for p in dev.orbe.vidro.android dev.orbe.vidro.android.leve dev.orbe.vidro.android.forte; do cmd overlay disable --user 0 $p >/dev/null 2>&1; done
    case "$(get nivel)" in
        leve) cmd overlay enable --user 0 dev.orbe.vidro.android.leve ;;
        forte) cmd overlay enable --user 0 dev.orbe.vidro.android.forte ;;
        nenhum) ;;
        *) cmd overlay enable --user 0 dev.orbe.vidro.android ;;
    esac
    if [ "$(get cantos)" = on ]; then cmd overlay enable --user 0 dev.orbe.vidro.cantos; else cmd overlay disable --user 0 dev.orbe.vidro.cantos; fi
    liga() { if [ "$2" = 1 ]; then cmd overlay enable --user 0 dev.orbe.vidro.$1; else cmd overlay disable --user 0 dev.orbe.vidro.$1; fi; }
    c=$(get colunas); liga col3 $([ "$c" = 3 ] && echo 1); liga col4 $([ "$c" = 4 ] && echo 1)
    a=$(get altura); liga baixa $([ "$a" = baixa ] && echo 1); liga alta $([ "$a" = alta ] && echo 1)
    liga icones $([ "$(get icones)" = grandes ] && echo 1)
    q=$(get qqs); liga qqs6 $([ "$q" = 6 ] && echo 1); liga qqs8 $([ "$q" = 8 ] && echo 1)
    cmd overlay enable --user 0 dev.orbe.vidro.systemui
    settings put global disable_window_blurs 0
}
case "$1" in
    nivel) set_ nivel "$2"; aplicar ;;
    cantos|colunas|altura|icones|qqs) set_ "$1" "$2"; aplicar ;;
    aplicar) aplicar ;;
    estado) echo "$(get nivel) $(get cantos) $(get colunas) $(get altura) $(get icones) $(get qqs)" ;;
esac
