#!/usr/bin/env bash
# Monta o Orbe Pastas (módulo LSPosed) sem Gradle: javac -> d8 -> aapt2 -> apksigner.
#   ./build.sh   ->  out/orbe-pastas-<versão>.apk
set -eo pipefail
cd "$(dirname "$0")"
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}
BT=$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)
JAR="$SDK/platforms/android-36/android.jar"
VER=$(sed -n 's/.*android:versionName="\([^"]*\)".*/\1/p' AndroidManifest.xml)
rm -rf build && mkdir -p build/classes build/dex build/gen out

# Recursos primeiro (gera o R.java usado pelo widget)
"$BT/aapt2" compile --dir res -o build/res.zip
"$BT/aapt2" link -o build/unsigned.apk -I "$JAR" --manifest AndroidManifest.xml -A assets build/res.zip --java build/gen

javac -nowarn -source 17 -target 17 -encoding UTF-8 \
    -classpath "$JAR:libs/xposed-api-82.jar:libs/hiddenapibypass-6.2.jar" -d build/classes $(find src build/gen -name '*.java') 2>&1 | grep -v '^warning\|^Note\|^1 warning' || true
ls build/classes/dev/orbe/pastas/Hook.class >/dev/null || { echo "javac falhou"; exit 1; }
"$BT/d8" --release --min-api 31 --lib "$JAR" --classpath libs/xposed-api-82.jar \
    --output build/dex $(find build/classes -name '*.class') libs/hiddenapibypass-6.2.jar
(cd build/dex && zip -q ../unsigned.apk classes.dex 2>/dev/null || python3 -c "
import zipfile; z=zipfile.ZipFile('../unsigned.apk','a'); z.write('classes.dex'); z.close()")
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk

# Chave própria do Orbe (fora do backup: ~/.local/share/orbe-keys)
KS="$HOME/.local/share/orbe-keys/android-keystore.jks"
if [ ! -f "$KS" ]; then
    mkdir -p "$(dirname "$KS")"
    keytool -genkeypair -keystore "$KS" -storepass orbe-android -keypass orbe-android -alias orbe \
        -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Orbe" >/dev/null 2>&1
fi
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:orbe-android --ks-key-alias orbe \
    --out "out/orbe-pastas-$VER.apk" build/aligned.apk
cp "out/orbe-pastas-$VER.apk" "out/orbe-configuration-$VER.apk"; echo "out/orbe-configuration-$VER.apk"
