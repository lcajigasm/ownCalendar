#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
set -eo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
derived="${OWNCAL_DERIVED_DATA:-.build/Xcode}"
if [[ "${1:-}" == "--clean" ]]; then
 derived=$(mktemp -d .build/Xcode.XXXXXXXX)
fi
mkdir -p "$derived"
python3 scripts/oauth.py "$derived/Host.plist"
for mode in Debug Release; do
 xcodebuild -quiet OWNCAL_HOST_INFO="$(cd "$derived" && pwd)/Host.plist" -project ownCalendar.xcodeproj -scheme OwnCalendar -configuration "$mode" -destination 'platform=macOS,arch=arm64' -derivedDataPath "$derived" build > ".build/$mode.log" 2>&1 || { grep -E 'error:|failed' ".build/$mode.log" | cut -c1-300 | head; exit 1; }
 app="$derived/Build/Products/$mode/OwnCalendar.app"
 python3 scripts/oauth.py --verify "$app/Contents/Info.plist"
 python3 scripts/verify_bundle.py "$app"
 test -s "$app/Contents/Resources/OwnCalendar.sdef"
 sdef "$app" | grep "open calendar link" > /dev/null
 echo "$mode verified"
 # A Developer ID package runs its own smoke test on the signed copy. An ad hoc
 # launch first would create the sandbox container under a different
 # signature, and macOS then holds the signed app at a confirmation prompt.
 if [[ -z "${MACOS_SIGN_IDENTITY:-}" ]]; then
  "$app/Contents/MacOS/OwnCalendar" --smoke-test
 fi
done
