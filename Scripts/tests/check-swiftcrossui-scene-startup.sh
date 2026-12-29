#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  printf 'Usage: bash %s /path/to/swift-cross-ui-checkout\n' "$0" >&2
  exit 2
fi

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
pin=f673fcd5201ae8f94bd0a6bf8c3aaa6882084740
source_path=Sources/SwiftCrossUI/_App.swift
patch="$here/../patches/hashfleet-desktop-scene-startup.patch"
probe="$here/SwiftCrossUISceneStartupProbe.swift"
work=$(mktemp -d "${JCODE_SCRATCH_DIR:-${TMPDIR:-/tmp}}/hf-scene-startup.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/patched/$(dirname "$source_path")"

git -C "$1" show "$pin:$source_path" > "$work/_App.swift"
check_hash() {
  local file=$1 expected=$2 actual
  actual=$(shasum -a 256 < "$file")
  if [[ ${actual%% *} != "$expected" ]]; then
    printf 'Unexpected SHA-256 for %s\n' "$file" >&2
    return 1
  fi
}
check_hash "$work/_App.swift" dbf513d639095c71f6ab521b69afebc553b787d936e44d4dd455ecc55236f4b4
cp "$work/_App.swift" "$work/patched/$source_path"
(
  cd -- "$work/patched"
  git -c core.autocrlf=false apply --check "$patch"
  git -c core.autocrlf=false apply "$patch"
)
check_hash "$work/patched/$source_path" b51cadf9fa110b9f612b2e61c62b0f097678b7c772783fc90d118042fbe1d122

swiftc -swift-version 6 -parse-as-library "$work/_App.swift" "$probe" -o "$work/baseline"
swiftc -swift-version 6 -parse-as-library "$work/patched/$source_path" "$probe" -o "$work/patched-probe"

# The unpatched dependency must fail for the intended reason, not a crash.
for scenario in activation coalescing; do
  if result=$("$work/baseline" "$scenario" 2>&1); then
    printf 'Unpatched dependency unexpectedly passed %s\n' "$scenario" >&2
    exit 1
  else
    code=$?
    if [[ $code != 1 || $result != "FAIL $scenario: expected "*", observed [false]" ]]; then
      printf 'Unexpected unpatched dependency result: %s (exit %s)\n' "$result" "$code" >&2
      exit 1
    fi
    printf 'Expected unpatched failure: %s\n' "$result"
  fi
  "$work/patched-probe" "$scenario"
done
"$work/baseline" no-event
"$work/patched-probe" no-event
