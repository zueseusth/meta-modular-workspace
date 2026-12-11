#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p build/artifacts build/package/Payload

xcodebuild -version > build/artifacts/BUILD_REPORT.txt
printf '\nCommit: %s\n' "${GITHUB_SHA:-local}" >> build/artifacts/BUILD_REPORT.txt
printf 'Target: iPad, iPadOS 16 or later\nSigning: disabled; this IPA requires signing before installation.\n' >> build/artifacts/BUILD_REPORT.txt

xcodebuild \
  -project ios/META.xcodeproj \
  -scheme META \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/device \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

meta_app='build/device/Build/Products/Release-iphoneos/META.app'
test -f "$meta_app/META"
plutil -lint "$meta_app/Info.plist"
file "$meta_app/META" | tee -a build/artifacts/BUILD_REPORT.txt
xcrun lipo -verify_arch arm64 "$meta_app/META"
python3 - "$meta_app" <<'PY'
from pathlib import Path
import plistlib, sys
app = Path(sys.argv[1])
info = plistlib.loads((app / 'Info.plist').read_bytes())
assert info['UIDeviceFamily'] == [2], info.get('UIDeviceFamily')
assert info['CFBundleIdentifier'] == 'com.zueseusth.meta.workspace'
assert info['CFBundleExecutable'] == 'META'
assert info.get('DTPlatformName') == 'iphoneos', info.get('DTPlatformName')
assert not (app / 'embedded.mobileprovision').exists()
assert not (app / '_CodeSignature').exists()
assert float(info['MinimumOSVersion']) >= 16.0
print('Validated: iPad family, device platform, bundle ID, unsigned app.')
PY

rm -rf build/package/Payload/META.app
ditto "$meta_app" build/package/Payload/META.app
(cd build/package && /usr/bin/zip -qry ../artifacts/META-unsigned.ipa Payload)
unzip -t build/artifacts/META-unsigned.ipa
(cd build/artifacts && shasum -a 256 META-unsigned.ipa > SHA256SUMS.txt)
cp ios/README.md build/artifacts/README.md
printf 'Device build: PASS\nArchive validation: PASS\n\n' >> build/artifacts/BUILD_REPORT.txt
