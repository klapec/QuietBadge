#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd -P)"
app="$out/QuietBadge.app"
cache="$out/cache"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$out/QuietBadge.iconset"

xcrun swiftc -warnings-as-errors -module-cache-path "$cache" Preferences.swift Tests.swift -o "$out/Tests"
"$out/Tests"
xcrun swiftc -warnings-as-errors -module-cache-path "$cache" Icon.swift -o "$out/generate-icon"
"$out/generate-icon" "$out/QuietBadge.iconset"
iconutil -c icns "$out/QuietBadge.iconset" -o "$app/Contents/Resources/QuietBadge.icns"

cp Info.plist "$app/Contents/"
xcrun swiftc -warnings-as-errors -module-cache-path "$cache" -O App.swift Preferences.swift -o "$app/Contents/MacOS/QuietBadge"
codesign --force --sign - --entitlements QuietBadge.entitlements "$app"
codesign --verify --strict --verbose=2 "$app"
