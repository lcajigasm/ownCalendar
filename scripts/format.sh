#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
set -eu
formatter=$(xcrun --find swift-format 2>/dev/null || echo /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-format)
"$formatter" format -ir Sources
"$formatter" lint -r --strict Sources
