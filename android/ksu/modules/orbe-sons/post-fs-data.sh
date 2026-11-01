#!/system/bin/sh
# Troca os sons padrão da ROM pelos do módulo com bind mount, arquivo por
# arquivo (o KernelSU daqui não monta a pasta system/ dos módulos).
MOD=$(cd "$(dirname "$0")" && pwd)

liga() { # liga <arquivo do módulo> <caminho na ROM>
    [ -f "$2" ] && mount -o bind "$MOD/audio/$1" "$2"
}

# Toque, notificação e alarme: o padrão muda de ROM para ROM, então segue o
# nome que a própria ROM declara.
for par in ringtones/toque.ogg:ro.config.ringtone \
           notifications/notificacao.ogg:ro.config.notification_sound \
           alarms/alarme.ogg:ro.config.alarm_alert; do
    nome=$(getprop "${par#*:}")
    [ -n "$nome" ] || continue
    pasta=$(dirname "${par%%:*}")
    for base in /product/media/audio /system/media/audio; do
        liga "${par%%:*}" "$base/$pasta/$nome"
    done
done

for f in "$MOD"/audio/ui/*.ogg; do
    liga "ui/${f##*/}" "/product/media/audio/ui/${f##*/}"
done
