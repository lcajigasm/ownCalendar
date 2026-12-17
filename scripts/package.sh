#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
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
python3 scripts/oauth.py --verify "$app/Contents/Info.plist"
python3 scripts/verify_bundle.py --preview-release "$app"
version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
for arch in arm64 x86_64; do lipo "$app/Contents/MacOS/OwnCalendar" -verify_arch "$arch"; done
name="ownCalendar-$version-universal"
mkdir -p .build/dist
tmp=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
mounted=false
cleanup() {
  if $mounted; then hdiutil detach "$tmp/mount" || return; fi
  rm -rf "$tmp"
  if [[ "$derived" != .build/Xcode ]]; then rm -rf "$derived"; fi
}
trap cleanup EXIT
check=(--preview-release)
if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  # Developer ID. The App Group is granted by each bundle's own profile, so
  # every signature carries its application identifier and team. Extensions
  # are signed before the app that contains them.
  team="${APPLE_TEAM_ID:?APPLE_TEAM_ID is required to sign with Developer ID}"
  check=(--distribution "$team")
  notarize() {
    xcrun notarytool submit "$1" --wait \
      --key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID"
  }
  sign() {
    local bundle="$1" permissions="$tmp/$3.entitlements"
    cp "$2" "$permissions"
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $team.$3" \
      -c "Add :com.apple.developer.team-identifier string $team" "$permissions"
    cp "Extensions/Profiles/$4.provisionprofile" "$bundle/Contents/embedded.provisionprofile"
    codesign --force --options runtime --timestamp --entitlements "$permissions" \
      --sign "$MACOS_SIGN_IDENTITY" "$bundle"
  }
  mkdir "$tmp/signed"
  ditto "$app" "$tmp/signed/OwnCalendar.app"
  app="$tmp/signed/OwnCalendar.app"
  if [[ -n "${GITHUB_SHA:-}" ]]; then
    printf 'https://github.com/lcajigasm/ownCalendar/tree/%s\n' "$GITHUB_SHA" > "$app/Contents/Resources/Source.txt"
  fi
  for extension in Widgets Share; do
    sign "$app/Contents/PlugIns/$extension.appex" Extensions/Extensions.entitlements \
      "dev.owncalendar.mac.$extension" "$extension"
  done
  sign "$app" Extensions/Host.entitlements dev.owncalendar.mac OwnCalendar
  python3 scripts/verify_bundle.py "${check[@]}" "$app"
  # The ticket goes on the app as well as on the image: Homebrew and Finder
  # copy the app out, and Gatekeeper then looks for it on the bundle.
  ditto -c -k --keepParent "$app" "$tmp/OwnCalendar.zip"
  notarize "$tmp/OwnCalendar.zip"
  rm "$tmp/OwnCalendar.zip"
  xcrun stapler staple "$app"
fi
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
if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  codesign --force --timestamp --sign "$MACOS_SIGN_IDENTITY" "$tmp/$name.dmg"
  notarize "$tmp/$name.dmg"
  xcrun stapler staple "$tmp/$name.dmg"
fi
hdiutil attach -readonly -nobrowse -mountpoint "$tmp/mount" "$tmp/$name.dmg"
mounted=true
test "$(readlink "$tmp/mount/Applications")" = /Applications
ditto "$tmp/mount/OwnCalendar.app" "$tmp/OwnCalendar.app"
hdiutil detach "$tmp/mount"
mounted=false
python3 scripts/verify_bundle.py "${check[@]}" "$tmp/OwnCalendar.app"
python3 -m scripts.apple_release "$tmp/OwnCalendar.app" \
  "$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)" \
  "$(plutil -extract CFBundleVersion raw -o - Info.plist)"
for notice in LICENSE NOTICE.txt; do
  cmp "$notice" "$tmp/OwnCalendar.app/Contents/Resources/$notice"
done
codesign --verify --deep --strict "$tmp/OwnCalendar.app"
if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  xcrun stapler validate "$tmp/$name.dmg"
  xcrun stapler validate "$tmp/OwnCalendar.app"
  spctl --assess --type open --context context:primary-signature -vv "$tmp/$name.dmg"
  spctl --assess --type execute -vv "$tmp/OwnCalendar.app"
fi
"$tmp/OwnCalendar.app/Contents/MacOS/OwnCalendar" --smoke-test
if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  python3 scripts/verify_widget_group.py "$tmp/OwnCalendar.app" --team "$team"
fi
(cd "$tmp" && shasum -a 256 "$name.dmg" > "$name.dmg.sha256" && shasum -a 256 -c "$name.dmg.sha256")
mv "$tmp/$name.dmg" "$tmp/$name.dmg.sha256" .build/dist/
echo ".build/dist/$name.dmg"
