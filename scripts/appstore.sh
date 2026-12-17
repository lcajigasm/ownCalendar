#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
case "${1:-}" in
  --unsigned) settings=(CODE_SIGNING_ALLOWED=NO) ;;
  --signed) settings=("DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM:?Set DEVELOPMENT_TEAM first}") ;;
  *) echo 'Usage: scripts/appstore.sh --unsigned | --signed' >&2; exit 2 ;;
esac
mkdir -p .build
directory="$PWD/$(mktemp -d .build/AppStore.XXXXXXXX)"
python3 scripts/check_version.py
if [[ "$1" == --signed ]]; then export OWNCAL_REQUIRE_OAUTH=1; fi
python3 scripts/oauth.py "$directory/Host.plist"
archive="$directory/OwnCalendar.xcarchive"
xcodebuild -quiet -project ownCalendar.xcodeproj -scheme OwnCalendar -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build/StoreDD -archivePath "$archive" \
  -xcconfig Extensions/Provisioned.xcconfig OWNCAL_HOST_INFO="$directory/Host.plist" "${settings[@]}" archive
app="$archive/Products/Applications/OwnCalendar.app"
contents="$app/Contents"
python3 scripts/oauth.py --verify "$contents/Info.plist"
test -s "$contents/Resources/AppIcon.icns"
plutil -lint "$contents/Resources/PrivacyInfo.xcprivacy"
plutil -extract LSApplicationCategoryType raw "$contents/Info.plist"
for product in "$app" "$contents/PlugIns/Widgets.appex" "$contents/PlugIns/Share.appex"; do
  executable=$(plutil -extract CFBundleExecutable raw "$product/Contents/Info.plist")
  arches=$(lipo -archs "$product/Contents/MacOS/$executable")
  echo "$executable: $arches"
  [[ " $arches " == *" arm64 "* && " $arches " == *" x86_64 "* ]]
  if [[ "$1" == --signed ]]; then
    codesign --verify --strict "$product"
    codesign -d --entitlements - --xml "$product" | python3 -c '
import plistlib, sys
entitlements = plistlib.loads(sys.stdin.buffer.read())
if "group.dev.owncalendar.mac" not in entitlements.get("com.apple.security.application-groups", []):
    sys.exit("Missing ownCalendar App Group")
if not entitlements.get("com.apple.security.app-sandbox"):
    sys.exit("Missing sandbox")
'
  fi
done
python3 scripts/verify_store.py "$archive"
for target in Mobile TV; do
  platform=iOS
  if [[ "$target" == TV ]]; then platform=tvOS; fi
  archive="$directory/OwnCalendar$target.xcarchive"
  xcodebuild -quiet -project ownCalendar.xcodeproj -scheme "OwnCalendar$target" \
    -configuration Release -destination "generic/platform=$platform" \
    -derivedDataPath ".build/${target}DD" -archivePath "$archive" "${settings[@]}" archive
  python3 scripts/verify_store.py "$archive"
  if [[ "$1" == --signed ]]; then
    codesign --verify --strict "$archive/Products/Applications/OwnCalendar$target.app"
  fi
done
echo "$directory"
