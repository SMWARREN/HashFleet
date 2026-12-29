#!/bin/bash
# Called by build.sh in a fresh staging directory. Do not edit the shared package.
set -euo pipefail
out=$1
lib="$out/lib/arm64-v8a"
mkdir -p "$lib"
llvm=("$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*)
resources="$SWIFT_ANDROID_SDK/swift-android/swift-resources/usr/lib/swift-aarch64"
clang=("$SWIFT_USR"/lib/clang/*/include/stddef.h)
compiler=("$SWIFT_USR/bin/swiftc" -target aarch64-unknown-linux-android28 -package-name HashFleet
    -sdk "$llvm/sysroot" -resource-dir "$resources" -Xcc "-resource-dir=$(dirname "$(dirname "$clang")")"
    -module-cache-path "$out/cache" -O -whole-module-optimization -parse-as-library)
core=(../Sources/HashFleetCore/{JSONValue,MinerInfo,MinerDevice,MinerEndpoint,FleetFormat,HashrateUnit,MinerAPIClient,MinerScoreboardEntry,MinerCapabilities,MiningInsightsMath,FleetScheduledCheck,XMRigAPIClient,Platform/PlatformHTTP}.swift
    ../Sources/HashFleetCore/{CryptoAddressValidator,MiningInsightsAddress,CashAddress,DigiByteAddress,ConfiguredMiningPool,MiningInsightsModels,MiningInsightsCoinGeckoEntry,MiningInsightsParser,MiningInsightsBitcoinCash,MiningInsightsDigiByte,MiningInsightsClient,SoloMiningHTTPClient,SoloFuryClient,SoloFuryModels}.swift core/*.swift)
shared=(../App/DesktopShared/{MinerSnapshot,DemoFleet,NumberFirstPreview}.swift ../App/Features/Tour/FleetGuidedDemoSteps.swift
    ../App/Features/Miner/MinerTuning{Draft,PoolDraft}.swift ../App/Store/MinerCapabilityPresentation.swift)
shasum -a 256 "${core[@]}" "${shared[@]}" > "$out/shared.sha256"
"${compiler[@]}" -module-name HashFleetCore -emit-module -emit-module-path "$out/HashFleetCore.swiftmodule" \
    -emit-object -o "$out/core.o" "${core[@]}"
"${compiler[@]}" -I "$out" -module-name AndroidFleet -emit-object -o "$out/app.o" "${shared[@]}" ./*.swift
cc="$llvm/bin/aarch64-linux-android28-clang"
"$cc" -fPIC -c jni.c -o "$out/jni.o"
"$SWIFT_USR/bin/swift-autolink-extract" "$out/core.o" "$out/app.o" -o "$out/swift.libs"
"$cc" -shared -Wl,-z,defs,-z,max-page-size=16384,-soname,libfleet.so -Wl,--as-needed \
    "$resources/android/aarch64/swiftrt.o" "$out/core.o" "$out/app.o" "$out/jni.o" \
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
