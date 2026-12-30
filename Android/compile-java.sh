#!/bin/bash
# Share the actual preview resource and Java compilation with SonarJava.
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_HOME:?}" "${JAVA_HOME:?}"
# Verify pinned shared inputs before aapt2 or javac runs.
shasum -a 256 -c inputs.sha256
tools=${BUILD_TOOLS:-$ANDROID_HOME/build-tools/36.0.0}
platform="$ANDROID_HOME/platforms/android-36/android.jar"

if [[ $1 == --sonar ]]; then
    out="$PWD/../build/sonar/android"
    mkdir -p "$out"
    cp "$platform" "$out/android.jar"
else
    out=$1
fi
assets=../App/Resources/Assets.xcassets
mkdir -p "$out"/{res/drawable-nodpi,classes,assets}
if [[ -d res ]]; then cp -R res/. "$out/res/"; fi
cp "$assets/AppIcon.appiconset/AppIconLight.png" "$out/res/drawable-nodpi/icon.png"
cp "$assets/MinerFans.imageset/miner-fans@3x.png" "$out/res/drawable-nodpi/fans.png"
cp ../LICENSE "$out/assets/HashFleet.txt"
"$tools/aapt2" compile --dir "$out/res" -o "$out/res.zip"
"$tools/aapt2" link -I "$platform" --manifest AndroidManifest.xml -A "$out/assets" \
    --java "$out" -o "$out/base.apk" "$out/res.zip"
"$JAVA_HOME/bin/javac" -encoding UTF-8 -source 8 -target 8 -bootclasspath "$tools/core-lambda-stubs.jar:$platform" \
    -d "$out/classes" "$out/app/hashfleet/preview/R.java" ./*.java
test -s "$out/classes/app/hashfleet/preview/MainActivity.class"
