#!/system/bin/sh
# Aplica o estilo de ícones (pacote.txt) e a cor do tema (cor.txt) pelas
# opções de tema da própria ROM (theme_customization_overlay_packages).
# cor.txt = "papel" segue o papel de parede; senão uma cor hex (ex.: 7A3FC4).
# estilo.txt = VIBRANT (roxo forte), TONAL_SPOT (discreto) ou EXPRESSIVE.
MOD=$(cd "$(dirname "$0")" && pwd)
p=$(cat "$MOD/pacote.txt"); c=$(cat "$MOD/cor.txt"); e=$(cat "$MOD/estilo.txt" 2>/dev/null || echo VIBRANT)
if [ "$c" = papel ]; then
    J='"android.theme.customization.color_source":"home_wallpaper"'
else
    J='"android.theme.customization.color_source":"preset","android.theme.customization.system_palette":"'$c'","android.theme.customization.accent_color":"'$c'"'
fi
J=$J',"android.theme.customization.theme_style":"'$e'","android.theme.customization.color_both":"1"'
if [ "$p" != original ]; then
    for alvo in android systemui settings launcher themepicker; do
        J=$J',"android.theme.customization.icon_pack.'$alvo'":"com.android.theme.icon_pack.'$p'.'$alvo'"'
    done
fi
settings put secure theme_customization_overlay_packages "{$J}"
[ "$c" = papel ] && cn="segue o papel de parede" || cn="#$c"
sed -i "s|^description=.*|description=Ícones do sistema: $p. Cor do tema: $cn. Ação = próximo estilo de ícones (muda na hora).|" "$MOD/module.prop"
echo "Ícones: $p · cor: $cn"
