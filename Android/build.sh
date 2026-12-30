#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_HOME:?}" "${JAVA_HOME:?}" "${ANDROID_NDK_HOME:?}" "${SWIFT_USR:?}" "${SWIFT_ANDROID_SDK:?}"
tools=${BUILD_TOOLS:-$ANDROID_HOME/build-tools/36.0.0}
platform="$ANDROID_HOME/platforms/android-36/android.jar"
export PATH="$JAVA_HOME/bin:$PATH"
commit=$(git rev-parse --verify HEAD)
clean_checkout() {
    [[ $(git rev-parse HEAD) == "$commit" && -z $(git status --porcelain --untracked-files=normal) ]] || {
        echo 'Build the preview from a clean checkout.' >&2
        exit 1
    }
}
clean_checkout
python3 -B preview.py tools "$tools"
mkdir -p .build
out=$(mktemp -d "$PWD/.build/preview.XXXXXXXX")
bash native.sh "$out"
mkdir -p "$out/assets"
cp "$SWIFT_USR/share/swift/LICENSE.txt" "$out/assets/Swift.txt"
cp "$ANDROID_NDK_HOME/NOTICE" "$out/assets/AndroidNDK.txt"
bash compile-java.sh "$out"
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
apk=HashFleet-0.4.0-${commit:0:12}-arm64-v8a.apk
"$tools/apksigner" sign --ks "$keys/preview.p12" --ks-pass "file:$keys/password" --ks-key-alias preview \
    --out "$apk" aligned.apk
"$tools/apksigner" verify --verbose "$apk"
"$tools/zipalign" -c -P 16 4 "$apk"
clean_checkout
python3 -B ../../preview.py verify "$apk" "$commit"
shasum -a 256 -c "$apk.sha256"
echo "$out/$apk"
