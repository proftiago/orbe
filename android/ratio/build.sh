#!/usr/bin/env bash
# Monta o Orbe Ratio (launcher) sem Gradle: aapt2 -> javac -> d8 -> apksigner.
#   ./build.sh            ->  out/orbe-ratio-<versão>.apk
#   ./build.sh install    ->  monta, instala pelo adb e libera widgets/uso/root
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
ls build/classes/dev/orbe/ratio/Ratio.class >/dev/null 2>&1 || { echo "javac falhou"; exit 1; }
"$BT/d8" --release --min-api 31 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
python3 -c "
import zipfile; z=zipfile.ZipFile('build/unsigned.apk','a'); z.write('build/dex/classes.dex','classes.dex'); z.close()"
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk

# Chave própria do Orbe (fora do backup: ~/.local/share/orbe-keys)
KS="$HOME/.local/share/orbe-keys/android-keystore.jks"
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:orbe-android --ks-key-alias orbe \
    --out "out/orbe-ratio-$VER.apk" build/aligned.apk
echo "out/orbe-ratio-$VER.apk"

if [ "$1" = install ]; then
    adb install -r "out/orbe-ratio-$VER.apk"
    # Sugestões pelo uso, notificações para o Tree e internet (esta ROM bloqueia a rede de apps novos)
    adb shell appops set dev.orbe.ratio GET_USAGE_STATS allow || true
    adb shell cmd notification allow_listener dev.orbe.ratio/dev.orbe.ratio.TreeListener || true
    U=$(adb shell pm list packages -U dev.orbe.ratio | grep -o 'uid:[0-9]*' | cut -d: -f2)
    [ -n "$U" ] && adb shell service call netpolicy 3 i32 "$U" i32 262144 >/dev/null || true
fi
