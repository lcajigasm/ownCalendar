#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
derived=.build/Xcode
case "${1:-}" in
  "")
    # Xcode can keep an old embedded extension when only signing settings change.
    derived=$(mktemp -d "$PWD/.build/package-build.XXXXXXXX")
    trap 'rm -rf "$derived"' EXIT
    OWNCAL_DERIVED_DATA="$derived" scripts/xcode.sh
    ;;
  --skip-build) ;;
  *) echo "Usage: scripts/package.sh [--skip-build]" >&2; exit 2 ;;
esac
app="$derived/Build/Products/Release/OwnCalendar.app"
python3 scripts/verify_bundle.py --preview-release "$app"
version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
lipo "$app/Contents/MacOS/OwnCalendar" -verify_arch arm64
name="ownCalendar-$version-arm64"
mkdir -p .build/dist
tmp=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
mounted=false
cleanup() {
  if $mounted; then hdiutil detach "$tmp/mount" || return; fi
  rm -rf "$tmp"
  if [[ "$derived" != .build/Xcode ]]; then rm -rf "$derived"; fi
}
trap cleanup EXIT
mkdir "$tmp/stage" "$tmp/mount"
ditto "$app" "$tmp/stage/OwnCalendar.app"
ln -s /Applications "$tmp/stage/Applications"
hdiutil create -volname ownCalendar -srcfolder "$tmp/stage" -format UDZO "$tmp/$name.dmg"
# macOS sometimes still holds the new image briefly after create returns.
for delay in 1 2 4 0; do
  if hdiutil verify "$tmp/$name.dmg"; then break; fi
  if [[ "$delay" == 0 ]]; then exit 1; fi
  sleep "$delay"
done
hdiutil attach -readonly -nobrowse -mountpoint "$tmp/mount" "$tmp/$name.dmg"
mounted=true
test "$(readlink "$tmp/mount/Applications")" = /Applications
ditto "$tmp/mount/OwnCalendar.app" "$tmp/OwnCalendar.app"
hdiutil detach "$tmp/mount"
mounted=false
python3 scripts/verify_bundle.py --preview-release "$tmp/OwnCalendar.app"
codesign --verify --deep --strict "$tmp/OwnCalendar.app"
"$tmp/OwnCalendar.app/Contents/MacOS/OwnCalendar" --smoke-test
(cd "$tmp" && shasum -a 256 "$name.dmg" > "$name.dmg.sha256" && shasum -a 256 -c "$name.dmg.sha256")
mv "$tmp/$name.dmg" "$tmp/$name.dmg.sha256" .build/dist/
echo ".build/dist/$name.dmg"
