#!/usr/bin/env bash
# Monta o Orbe Health (saúde) sem Gradle: aapt2 -> javac -> d8 -> apksigner.
#   ./build.sh            ->  out/orbe-health-<versão>.apk
#   ./build.sh install    ->  monta, instala pelo adb e libera as permissões de saúde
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
    -classpath "$JAR" -d build/classes $(find src build/gen -name '*.java') > build/javac.log 2>&1 || { grep -v '^Note:' build/javac.log; echo "javac falhou"; exit 1; }
"$BT/d8" --release --min-api 31 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
python3 -c "
import zipfile; z=zipfile.ZipFile('build/unsigned.apk','a'); z.write('build/dex/classes.dex','classes.dex'); z.close()"
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk

# Chave própria do Orbe (fora do backup: ~/.local/share/orbe-keys)
KS="$HOME/.local/share/orbe-keys/android-keystore.jks"
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:orbe-android --ks-key-alias orbe \
    --out "out/orbe-health-$VER.apk" build/aligned.apk
echo "out/orbe-health-$VER.apk"

if [ "$1" = install ]; then
    adb install -r --no-incremental "out/orbe-health-$VER.apk"
fi
if [ "$1" = install ]; then
    # As permissões de saúde também podem ser dadas pelo adb (sem passar pela tela do Health Connect)
    for p in $(sed -n 's/.*"android.permission.health.\([A-Z_0-9]*\)".*/\1/p' AndroidManifest.xml); do
        adb shell pm grant dev.orbe.health android.permission.health.$p 2>/dev/null || true
    done
    adb shell pm grant dev.orbe.health android.permission.READ_CALENDAR 2>/dev/null || true
    adb shell pm grant dev.orbe.health android.permission.WRITE_CALENDAR 2>/dev/null || true
    adb shell pm grant dev.orbe.health android.permission.POST_NOTIFICATIONS 2>/dev/null || true
    adb shell pm grant dev.orbe.health android.permission.ACCESS_COARSE_LOCATION 2>/dev/null || true
    # A Lunaris corta a internet de app novo (política REJECT_ALL); a IA precisa dela
    U=$(adb shell dumpsys package dev.orbe.health | grep -m1 -oE 'appId=[0-9]+' | cut -d= -f2)
    [ -n "$U" ] && adb shell "su -c 'service call netpolicy 3 i32 $U i32 262144'" >/dev/null || true
    # Chave da IA (fica só dentro do app; precisa de root para gravar na pasta dele)
    K="$HOME/.config/orbe/anthropic.key"
    if [ -f "$K" ] && adb shell "su -c id" 2>/dev/null | grep -q "uid=0"; then
        adb push "$K" /data/local/tmp/anthropic.key >/dev/null
        adb shell "su -c 'D=/data/data/dev.orbe.health/files; mkdir -p \$D; cp /data/local/tmp/anthropic.key \$D/; U=\$(stat -c %u /data/data/dev.orbe.health); chown -R \$U:\$U \$D; chmod 600 \$D/anthropic.key; chcon -R \$(stat -c %C /data/data/dev.orbe.health) \$D; rm /data/local/tmp/anthropic.key'" || true
    fi
fi
