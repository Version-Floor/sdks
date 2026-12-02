#!/bin/bash
# Lists public symbols without a doc comment, from a docbuild run. Exit 1 when any is found.
# Usage (from sdks/): ios/scripts/undocumented-symbols.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
dd="$(mktemp -d)"
trap 'rm -rf "$dd"' EXIT
# First concrete iOS Simulator the selected Xcode lists, else the generic simulator destination.
sim="$(xcodebuild -scheme VersionFloor -showdestinations 2>/dev/null | sed -nE 's/.*platform:iOS Simulator, arch:[a-z0-9_]+, id:([0-9A-F-]{36}),.*name:iPhone.*/\1/p' | head -n 1)"
if [ -n "$sim" ]; then dest="id=$sim"; else dest='generic/platform=iOS Simulator'; fi
xcodebuild docbuild -scheme VersionFloor -destination "$dest" -derivedDataPath "$dd" >/dev/null
python3 -I - "$dd" <<'PY'
import glob, json, sys
path = glob.glob(sys.argv[1] + '/Build/Intermediates.noindex/**/VersionFloor.symbols.json', recursive=True)[0]
missing = [
    s for s in json.load(open(path))['symbols']
    if s['accessLevel'] == 'public' and not s.get('docComment') and s.get('location')
]
for s in missing:
    print(s['location']['uri'].split('/')[-1], '.'.join(s['pathComponents']))
print('undocumented public symbols:', len(missing))
sys.exit(1 if missing else 0)
PY
