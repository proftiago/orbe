#!/usr/bin/env bash
# Monta o Orbe Início (launcher) sem Gradle: aapt2 -> javac -> d8 -> apksigner.
#   ./build.sh            ->  out/orbe-inicio-<versão>.apk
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
ls build/classes/dev/orbe/home/Home.class >/dev/null 2>&1 || { echo "javac falhou"; exit 1; }
"$BT/d8" --release --min-api 31 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
python3 -c "
import zipfile; z=zipfile.ZipFile('build/unsigned.apk','a'); z.write('build/dex/classes.dex','classes.dex'); z.close()"
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk

# Chave própria do Orbe (fora do backup: ~/.local/share/orbe-keys)
KS="$HOME/.local/share/orbe-keys/android-keystore.jks"
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:orbe-android --ks-key-alias orbe \
    --out "out/orbe-inicio-$VER.apk" build/aligned.apk
echo "out/orbe-inicio-$VER.apk"

if [ "$1" = install ]; then
    adb install -r "out/orbe-inicio-$VER.apk"
    # Widgets sem a pergunta "permitir?", sugestões pelo uso dos apps
    adb shell cmd appwidget grantbind --package dev.orbe.home --user 0 || true
    adb shell appops set dev.orbe.home GET_USAGE_STATS allow || true
fi
