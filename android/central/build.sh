#!/usr/bin/env bash
# Monta o Orbe Central (central de controle) sem Gradle: aapt2 -> javac -> d8 -> apksigner.
#   ./build.sh            ->  out/orbe-central-<versão>.apk
#   ./build.sh install    ->  monta, instala pelo adb, libera as permissões e liga o gesto
set -eo pipefail
cd "$(dirname "$0")"
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}
BT=$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)
JAR="$SDK/platforms/android-36/android.jar"
VER=$(sed -n 's/.*android:versionName="\([^"]*\)".*/\1/p' AndroidManifest.xml)
rm -rf build && mkdir -p build/classes build/dex build/gen out

"$BT/aapt2" compile --dir res -o build/res.zip
"$BT/aapt2" link -o build/unsigned.apk -I "$JAR" --manifest AndroidManifest.xml build/res.zip --java build/gen

javac -nowarn -Xlint:none -source 17 -target 17 -encoding UTF-8 \
    -classpath "$JAR" -d build/classes $(find src build/gen -name '*.java') 2>&1 | grep -v '^Note:' || true
ls build/classes/dev/orbe/controle/Gatilho.class >/dev/null 2>&1 || { echo "javac falhou"; exit 1; }
"$BT/d8" --release --min-api 31 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
python3 -c "
import zipfile; z=zipfile.ZipFile('build/unsigned.apk','a'); z.write('build/dex/classes.dex','classes.dex'); z.close()"
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk

# Chave própria do Orbe (fora do backup: ~/.local/share/orbe-keys)
KS="$HOME/.local/share/orbe-keys/android-keystore.jks"
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:orbe-android --ks-key-alias orbe \
    --out "out/orbe-central-$VER.apk" build/aligned.apk
echo "out/orbe-central-$VER.apk"

if [ "$1" = install ]; then
    P=dev.orbe.controle
    adb install -r "out/orbe-central-$VER.apk"
    # Permissões que o painel usa (sem perguntar no celular)
    adb shell appops set $P WRITE_SETTINGS allow
    adb shell cmd notification allow_dnd $P
    adb shell cmd notification allow_listener $P/$P.Midia
    for p in BLUETOOTH_CONNECT READ_PHONE_STATE; do adb shell pm grant $P android.permission.$p || true; done
    # Liga o serviço de acessibilidade (o gesto do canto direito), sem tirar os que já estão ligados
    S=$(adb shell settings get secure enabled_accessibility_services | tr -d '\r')
    case "$S" in *"$P/"*) ;; null|"") adb shell settings put secure enabled_accessibility_services "$P/$P.Gatilho" ;;
        *) adb shell settings put secure enabled_accessibility_services "$S:$P/$P.Gatilho" ;; esac
    adb shell settings put secure accessibility_enabled 1
fi
