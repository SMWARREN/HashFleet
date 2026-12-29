#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_HOME:?}" "${JAVA_HOME:?}" "${ANDROID_NDK_HOME:?}" "${SWIFT_USR:?}" "${SWIFT_ANDROID_SDK:?}"
tools=${BUILD_TOOLS:-$ANDROID_HOME/build-tools/36.0.0}
platform="$ANDROID_HOME/platforms/android-36/android.jar"
mkdir -p .build
out=$(mktemp -d "$PWD/.build/preview.XXXXXXXX")
bash native.sh "$out"
assets=../App/Resources/Assets.xcassets
mkdir -p "$out"/{res/drawable-nodpi,classes,assets}
if [[ -d res ]]; then cp -R res/. "$out/res/"; fi
cp "$assets/AppIcon.appiconset/AppIconLight.png" "$out/res/drawable-nodpi/icon.png"
cp "$assets/MinerFans.imageset/miner-fans@3x.png" "$out/res/drawable-nodpi/fans.png"
cp ../LICENSE "$out/assets/HashFleet.txt"
cp "$SWIFT_USR/share/swift/LICENSE.txt" "$out/assets/Swift.txt"
cp "$ANDROID_NDK_HOME/NOTICE" "$out/assets/AndroidNDK.txt"
"$tools/aapt2" compile --dir "$out/res" -o "$out/res.zip"
"$tools/aapt2" link -I "$platform" --manifest AndroidManifest.xml -A "$out/assets" \
    --java "$out" -o "$out/base.apk" "$out/res.zip"
"$JAVA_HOME/bin/javac" -encoding UTF-8 -source 8 -target 8 -bootclasspath "$tools/core-lambda-stubs.jar:$platform" \
    -d "$out/classes" "$out/app/hashfleet/preview/R.java" ./*.java
"$tools/d8" --lib "$platform" --min-api 28 --release --output "$out" "$out"/classes/app/hashfleet/preview/*.class
cd "$out"
zip -q -9 base.apk classes.dex lib/arm64-v8a/*.so
"$tools/zipalign" -P 16 -f 4 base.apk aligned.apk
# Preview signing is deliberately separate from Apple, Windows and any Play keys.
keys=${HF_PREVIEW_KEYS:-$HOME/Library/Application Support/HashFleetAndroidPreview}
umask 077
if [[ ! -e "$keys" ]]; then
    mkdir -m 700 "$keys"
    openssl rand -hex 32 > "$keys/password"
    "$JAVA_HOME/bin/keytool" -genkeypair -keyalg RSA -keysize 3072 -validity 10000 \
        -keystore "$keys/preview.p12" -storetype PKCS12 -storepass:file "$keys/password" \
        -alias preview -dname "CN=Hash Fleet Android Preview" -noprompt
fi
apk=HashFleet-0.3.0-arm64.apk
"$tools/apksigner" sign --ks "$keys/preview.p12" --ks-pass "file:$keys/password" --ks-key-alias preview \
    --out "$apk" aligned.apk
"$tools/apksigner" verify --verbose "$apk"
"$tools/zipalign" -c -P 16 4 "$apk"
shasum -a 256 "$apk"
echo "$out/$apk"
