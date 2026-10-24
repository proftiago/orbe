#!/system/bin/sh
for p in dev.orbe.vidro.systemui dev.orbe.vidro.android dev.orbe.vidro.android.leve dev.orbe.vidro.android.forte dev.orbe.vidro.cantos; do
    cmd overlay disable --user 0 $p
done
rm -f /data/adb/orbe-vidro.conf
for p in col3 col4 baixa alta icones qqs6 qqs8; do cmd overlay disable --user 0 dev.orbe.vidro.$p; done
