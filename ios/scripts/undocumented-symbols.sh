#!/bin/bash
# Lists public symbols without a doc comment, from a docbuild run. Exit 1 when any is found.
# Usage (from sdks/): ios/scripts/undocumented-symbols.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
dd="$(mktemp -d)"
trap 'rm -rf "$dd"' EXIT
# The generic destination never boots or installs on a simulator.
dest='generic/platform=iOS Simulator'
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
