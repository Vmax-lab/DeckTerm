#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
ANDROID_JAR=${ANDROID_JAR:-"$ANDROID_HOME/platforms/android-35/android.jar"}
test -f "$ANDROID_JAR"
OUT="$(mktemp -d)"
javac --release 8 -encoding UTF-8 -cp "$ANDROID_JAR:app/libs/*" -d "$OUT" app/src/main/java/org/deckterm/android/{DeviceKey,Profile,Link}.java tests/Smoke.java
export TEST_CP="$OUT:app/libs/*:$ANDROID_JAR"
node tests/local.cjs
