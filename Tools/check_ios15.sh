#!/bin/bash
# Compile against a current SDK while retaining the app's iOS 15 deployment target.
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"

if ! command -v xcodebuild >/dev/null 2>&1; then
    echo 'This check requires macOS and Xcode 15+ (Swift 5.9+).' >&2
    exit 127
fi

configuration="${1:-Release}"
case "$configuration" in
    Debug|Release) ;;
    *) echo 'Usage: bash Tools/check_ios15.sh [Debug|Release]' >&2; exit 2 ;;
esac

python3 Tools/generate_project.py
swift test
bash Tools/test_kove450rr.sh
bash Tools/test_carlife_discovery.sh
derived_data="$project_root/build/ios15-$configuration"
# Do not override IPHONEOS_DEPLOYMENT_TARGET on the command line: the Live
# Activity extension intentionally has a higher minimum (16.2) than the app.
xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit \
    -configuration "$configuration" -sdk iphoneos -destination 'generic/platform=iOS' \
    -derivedDataPath "$derived_data" CODE_SIGNING_ALLOWED=NO build

app="$derived_data/Build/Products/$configuration-iphoneos/TDSCarKit.app"
python3 - "$app" <<'PY'
import pathlib, plistlib, re, subprocess, sys, zipfile

app = pathlib.Path(sys.argv[1])
with (app / 'Info.plist').open('rb') as stream:
    info = plistlib.load(stream)
assert info['MinimumOSVersion'] == '15.0', info['MinimumOSVersion']
binary = app / info['CFBundleExecutable']
commands = subprocess.check_output(['xcrun', 'otool', '-l', str(binary)], text=True)
assert re.search(r'\bminos\s+15\.0\b', commands), 'Unexpected Mach-O deployment target'
for block in commands.split('Load command '):
    if re.search(r'/(ActivityKit|AppIntents)\.framework/', block):
        assert 'LC_LOAD_WEAK_DYLIB' in block, 'New system framework must be weak linked:\n' + block
print('Verified: iOS 15.0 app minimum and weak linking of newer system frameworks.')
configuration = app.parent.name.removesuffix('-iphoneos')
ipa = app.parents[3] / ('CarWithin-iOS15-' + configuration + '-unsigned.ipa')
with zipfile.ZipFile(ipa, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
    for path in sorted(app.rglob('*')):
        if path.is_file():
            archive.write(path, pathlib.PurePosixPath('Payload', app.name, path.relative_to(app).as_posix()))
print('Unsigned IPA (requires signing and accessory identity):', ipa)
PY

echo "Unsigned app: $app"
