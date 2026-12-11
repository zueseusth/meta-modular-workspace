#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p build/artifacts
report=build/artifacts/SIMULATOR_REPORT.txt
printf 'Simulator check started.\n' > "$report"

xcrun simctl list devices available --json > build/simulators.json
meta_simulator=$(python3 - <<'PY'
import json
from pathlib import Path
devices = json.loads(Path('build/simulators.json').read_text())['devices']
for runtime, items in reversed(list(devices.items())):
    if 'iOS' not in runtime:
        continue
    for device in items:
        if device.get('isAvailable') and device['name'].startswith('iPad'):
            print(device['udid'])
            raise SystemExit
PY
)
if [ -z "$meta_simulator" ]; then
  printf 'SKIPPED: no available iPad simulator on this runner.\n' >> "$report"
  exit 0
fi
printf 'Device UUID: %s\n' "$meta_simulator" >> "$report"

xcodebuild \
  -project ios/META.xcodeproj \
  -scheme META \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination "id=$meta_simulator" \
  -derivedDataPath build/simulator \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

if ! xcrun simctl boot "$meta_simulator"; then
  xcrun simctl list devices | grep -F "$meta_simulator" | grep -F '(Booted)'
fi
xcrun simctl bootstatus "$meta_simulator" -b
trap 'xcrun simctl shutdown "$meta_simulator" >/dev/null 2>&1 || true' EXIT
xcrun simctl install "$meta_simulator" build/simulator/Build/Products/Debug-iphonesimulator/META.app
xcrun simctl launch "$meta_simulator" com.zueseusth.meta.workspace | tee -a "$report"
sleep 12
xcrun simctl io "$meta_simulator" screenshot build/artifacts/META-iPad-simulator.png
printf 'PASS: build, install, launch command and screenshot completed.\nThe screenshot requires visual review; a successful launch command does not verify all web features.\n' >> "$report"
