#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
set -eo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
args=()
if [[ "${1:-}" == "--clean" ]]; then
    args=(--scratch-path "$(mktemp -d .build/verify.XXXXXXXX)")
fi
swift build "${args[@]}"
bin=$(swift build "${args[@]}" --show-bin-path)
"$bin/Checks"
"$bin/WidgetChecks"
bundle=.build/ownCalendar.app
mkdir -p "$bundle/Contents/MacOS"
cp "$bin/OwnCalendar" "$bundle/Contents/MacOS/"
mkdir -p "$bundle/Contents/Resources"
cp LICENSE NOTICE.txt AppIcon.icns PrivacyInfo.xcprivacy Automation/OwnCalendar.sdef "$bundle/Contents/Resources/"
python3 scripts/oauth.py "$bundle/Contents/Info.plist"
codesign --force --sign - --entitlements ownCalendar.entitlements "$bundle"
codesign --verify --strict "$bundle"
