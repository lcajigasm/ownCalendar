#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release --product Bench
bin="$(swift build -c release --show-bin-path)/Bench"
folder="$(mktemp -d "$PWD/.build/metrics.XXXXXXXX")"
echo "$folder"
sysctl -n hw.model machdep.cpu.brand_string hw.memsize > "$folder/machine.txt"
sw_vers >> "$folder/machine.txt"
xcrun xctrace version >> "$folder/machine.txt"
"$bin" seed "$folder/fixture.sqlite"
"$bin" run "$folder/fixture.sqlite" | tee "$folder/metrics.json"
xcrun xctrace record --template "Time Profiler" --output "$folder/bench.trace" --launch -- "$bin" run "$folder/fixture.sqlite"
xcrun xctrace export --input "$folder/bench.trace" --toc --output "$folder/index.xml"
grep -q 'time-profile' "$folder/index.xml"
xcrun xctrace export --input "$folder/bench.trace" --xpath '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]' --output "$folder/samples.xml"
grep -q '<row>' "$folder/samples.xml"
python3 scripts/metrics.py "$folder/metrics.json" "$@"
