#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
derived="${OWNCAL_DERIVED_DATA:-.build/Xcode}"
if [[ "${1:-}" == "--clean" ]]; then
 derived=$(mktemp -d .build/Xcode.XXXXXXXX)
fi
for mode in Debug Release; do
 xcodebuild -quiet -project ownCalendar.xcodeproj -scheme OwnCalendar -configuration "$mode" -destination 'platform=macOS,arch=arm64' -derivedDataPath "$derived" build > ".build/$mode.log" 2>&1 || { grep -E 'error:|failed' ".build/$mode.log" | cut -c1-300 | head; exit 1; }
 app="$derived/Build/Products/$mode/OwnCalendar.app"
 python3 scripts/verify_bundle.py "$app"
 test -s "$app/Contents/Resources/OwnCalendar.sdef"
 sdef "$app" | grep "open calendar link" > /dev/null
 echo "$mode verified"
 "$app/Contents/MacOS/OwnCalendar" --smoke-test
done
