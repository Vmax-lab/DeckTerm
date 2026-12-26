#!/bin/bash
# Uses Android build-tools 35, platform 35, JDK 17, Python 3.
set -eu
cd "$(dirname "$0")"
BT=${BT:-"$ANDROID_HOME/build-tools/35.0.0"}
ANDROID_JAR=${ANDROID_JAR:-"$ANDROID_HOME/platforms/android-35/android.jar"}
OUT=${DECK_OUT:-"$PWD/build"}
mkdir -p "$OUT"
B="$(mktemp -d "$OUT/build.XXXXXXXX")"
mkdir -p "$B/classes" "$B/dex"
"$BT/aapt2" compile --dir app/src/main/res -o "$B/res.zip"
"$BT/aapt2" link -I "$ANDROID_JAR" --manifest app/src/main/AndroidManifest.xml -A app/src/main/assets -o "$B/base.apk" "$B/res.zip"
find app/src/main/java -name '*.java' -print > "$B/sources"
javac -source 8 -target 8 -encoding UTF-8 -bootclasspath "$ANDROID_JAR:$BT/core-lambda-stubs.jar" -classpath 'app/libs/*' -d "$B/classes" @"$B/sources"
jar cf "$B/app.jar" -C "$B/classes" .
# D8 needs the Java 8/Android implementations in multi-release JARs.
python3 - "$B" <<'PY'
import sys,pathlib,zipfile
for file in pathlib.Path("app/libs").glob("*.jar"):
    with zipfile.ZipFile(file) as src, zipfile.ZipFile(pathlib.Path(sys.argv[1])/file.name,"w") as dst:
        for name in src.namelist():
            if name.endswith(".class") and not name.startswith("META-INF/") and name!="module-info.class":
                dst.writestr(name,src.read(name))
PY
java -Xmx2500m -cp "$BT/lib/d8.jar" com.android.tools.r8.D8 --release --min-api 26 --lib "$ANDROID_JAR" --output "$B/dex" "$B"/*.jar
(cd "$B/dex" && zip -q "$B/base.apk" classes*.dex)
"$BT/zipalign" -f 4 "$B/base.apk" "$B/aligned.apk"
if [ -z "${DECK_SIGN:-}" ]; then
    cp "$B/aligned.apk" "$OUT/DeckTerm-unsigned.apk"
    echo "Built unsigned APK in $OUT"
else
    "$BT/apksigner" sign --ks "$DECK_SIGN/release.p12" --ks-key-alias deckterm --ks-pass "file:$DECK_SIGN/pass" --out "$OUT/DeckTerm.apk" "$B/aligned.apk"
    "$BT/apksigner" verify --verbose "$OUT/DeckTerm.apk"
    "$BT/aapt" dump badging "$OUT/DeckTerm.apk" | grep -E '^(package:|sdkVersion:|targetSdkVersion:|uses-permission:|native-code:|supports-screens:)'
fi
