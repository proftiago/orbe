#!/usr/bin/env bash
# Monta os overlays do Orbe Vidro e coloca no módulo modules/orbe-vidro.
# Precisa do framework-res.apk e do SystemUI.apk do celular (recursos privados): ./build.sh <pasta-com-fw.apk-e-SystemUI.apk>
set -e
cd "$(dirname "$0")"
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}
BT=$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)
REF=${1:?pasta com fw.apk e SystemUI.apk}
KS="$HOME/.local/share/orbe-keys/android-keystore.jks"
OUT=../modules/orbe-vidro/system/product/overlay
mkdir -p build "$OUT"
for o in systemui framework framework-leve framework-forte cantos sui-col3 sui-col4 sui-baixa sui-alta sui-icones sui-qqs6 sui-qqs8; do
    rm -rf build/$o && mkdir -p build/$o
    "$BT/aapt2" compile --dir $o/res -o build/$o/res.zip
    INC="-I $REF/fw.apk"
    case $o in systemui|cantos|sui-*) INC="$INC -I $REF/SystemUI.apk" ;; esac
    "$BT/aapt2" link -o build/$o/unsigned.apk $INC --manifest $o/AndroidManifest.xml build/$o/res.zip --auto-add-overlay
    "$BT/zipalign" -f 4 build/$o/unsigned.apk build/$o/aligned.apk
    "$BT/apksigner" sign --ks "$KS" --ks-pass pass:orbe-android --ks-key-alias orbe --out "$OUT/OrbeVidro-$o.apk" build/$o/aligned.apk 2>/dev/null
    rm -f "$OUT/OrbeVidro-$o.apk.idsig"
    echo "$OUT/OrbeVidro-$o.apk"
done
