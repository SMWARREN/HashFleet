#!/bin/bash
# Called by build.sh in a fresh staging directory. Do not edit the shared package.
set -euo pipefail
cd "$(dirname "$0")"
out=$1
# SHA256 inputs pin unchanged shared sources to main merge base 0c200a0498fc5f170224f337fa128556224df90d.
# Verify shared inputs before creating compiler outputs.
shasum -a 256 -c inputs.sha256
lib="$out/lib/arm64-v8a"
mkdir -p "$lib"
llvm=("$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*)
resources="$SWIFT_ANDROID_SDK/swift-android/swift-resources/usr/lib/swift-aarch64"
clang=("$SWIFT_USR"/lib/clang/*/include/stddef.h)
compiler=("$SWIFT_USR/bin/swiftc" -target aarch64-unknown-linux-android28 -package-name HashFleet
    -sdk "$llvm/sysroot" -resource-dir "$resources" -Xcc "-resource-dir=$(dirname "$(dirname "$clang")")"
    -module-cache-path "$out/cache" -O -whole-module-optimization -parse-as-library)
"$SWIFT_USR/bin/swiftc" -target aarch64-unknown-linux-android28 -sdk "$llvm/sysroot" -resource-dir "$resources" \
    -Xcc "-resource-dir=$(dirname "$(dirname "$clang")")" -module-cache-path "$out/cache" \
    -O -whole-module-optimization -parse-as-library -module-name CryptoKit \
    -emit-module -emit-module-path "$out/CryptoKit.swiftmodule" -emit-object -o "$out/cryptokit.o" core/CryptoKit.swift
# Java owns transport. Stage just the pinned, unchanged parser declarations
# from the two clients whose native networking is not part of this bridge.
core=(core/PublicReadings.swift "$out/Parsers.swift")
shared=()
diagnostics=()
while read -r digest path; do
    case "$path" in
        ../Sources/HashFleetCore/XMRigAPIClient.swift) cpu=$path ;;
        ../Sources/HashFleetCore/SoloFuryClient.swift) pool=$path ;;
        ../Sources/HashFleetCore/*.swift) core+=("$path") ;;
        ../App/Features/Miner/MinerCompatibilityView.swift) capabilities=$path ;;
        ../App/Features/Miner/MinerDetailView+Supporting.swift) activepool=$path ;;
        ../App/Features/Miner/MinerDiagnosticsModel.swift|../App/Features/Miner/MinerDiagnosticsModel+*.swift) diagnostics+=("$path") ;;
        ../App/*.swift) shared+=("$path") ;;
    esac
done < inputs.sha256
{
    cat core/Parsers.swift.in
    awk '/^    private func parseSummary/ {copy=1} copy; copy && /^}/ {exit}' "$cpu"
    echo 'enum SoloFuryClient {'
    awk '/^    public static func parsePoolStats/ {copy=1} copy' "$pool"
} > "$out/Parsers.swift"
# The capability enum lives beside a SwiftUI screen. Do not compile the screen.
{
    echo 'import Foundation'
    echo 'import HashFleetCore'
    awk '/^enum MinerCapabilityPresentation / {copy=1} copy; copy && /^}/ {exit}' "$capabilities"
} > "$out/Capabilities.swift"
shared+=("$out/Capabilities.swift")
{
    echo 'import Foundation'
    echo 'import HashFleetCore'
    awk '/^struct MinerActivePool: / {copy=1} copy; copy && /^}/ {exit}' "$activepool"
} > "$out/ActivePool.swift"
shared+=("$out/ActivePool.swift")
# The diagnostics model is pinned, unchanged presentation math. Compile it with the bridge
# so Android rows match Mac labels, units and missing-versus-zero rules.
shared+=("${diagnostics[@]}")
shasum -a 256 "${core[@]}" "${shared[@]}" > "$out/shared.sha256"
"${compiler[@]}" -I "$out" -Xfrontend -import-module -Xfrontend FoundationNetworking -module-name HashFleetCore -emit-module -emit-module-path "$out/HashFleetCore.swiftmodule" \
    -emit-object -o "$out/core.o" "${core[@]}"
"${compiler[@]}" -I "$out" -module-name AndroidFleet -emit-object -o "$out/app.o" "${shared[@]}" ./*.swift
cc="$llvm/bin/aarch64-linux-android28-clang"
"$cc" -fPIC -c jni.c -o "$out/jni.o"
"$SWIFT_USR/bin/swift-autolink-extract" "$out/cryptokit.o" "$out/core.o" "$out/app.o" -o "$out/swift.libs"
"$cc" -shared -Wl,-z,defs,-z,max-page-size=16384,-soname,libfleet.so -Wl,--as-needed \
    "$resources/android/aarch64/swiftrt.o" "$out/cryptokit.o" "$out/core.o" "$out/app.o" "$out/jni.o" \
    -L"$resources/android" @"$out/swift.libs" -lc++_shared -lm -ldl -o "$lib/libfleet.so"
# Copy only the transitive runtime dependencies. Other .so files are Android system libraries.
copy_deps() {
    local dep source
    for dep in $("$llvm/bin/llvm-readelf" -d "$1" | awk '/NEEDED/ {gsub(/[][]/,"",$NF); print $NF}'); do
        [[ ! -f "$lib/$dep" ]] || continue
        source="$resources/android/$dep"
        if [[ $dep == libc++_shared.so ]]; then source="$llvm/sysroot/usr/lib/aarch64-linux-android/$dep"; fi
        if [[ -f $source ]]; then
            cp "$source" "$lib/"
            copy_deps "$lib/$dep"
        fi
    done
}
copy_deps "$lib/libfleet.so"
"$llvm/bin/llvm-strip" --strip-unneeded "$lib"/*.so
shasum -a 256 -c "$out/shared.sha256"
