#!/bin/bash
# Runs the instrumented smoke against tools/stub-server.mjs on a connected emulator.
# Usage: scripts/smoke.sh [--minified] [extra Gradle arguments]   (--minified builds the R8 "smokeRelease" type)
# Env: ANDROID_SERIAL picks the emulator (it must be yours); the stub binds a free port and is stopped on exit.
set -euo pipefail
export PATH="/Users/vbt/.nvm/versions/node/v26.13.1/bin:$PATH"
here="$(cd "$(dirname "$0")/.." && pwd)"
sdks="$(cd "$here/../.." && pwd)"

task="connectedDebugAndroidTest"
variant="debug"
extra=()
if [ "${1:-}" = "--minified" ]; then
  task="connectedSmokeReleaseAndroidTest"
  variant="smokeRelease"
  extra=(-PvgTestBuildType=smokeRelease)
  shift
fi

work="$(mktemp -d)"
stub_pid=""
cleanup() {
  if [ -n "$stub_pid" ]; then kill "$stub_pid" 2>/dev/null || true; wait "$stub_pid" 2>/dev/null || true; fi
  [ -f "$work/stub.log" ] && sort -u "$work/stub.log" | grep '^user-agent' || true
  rm -rf "$work"
}
trap cleanup EXIT

node "$sdks/tools/stub-server.mjs" --port 0 --fixture force_update --print-headers > "$work/stub.log" &
stub_pid=$!
for _ in $(seq 1 50); do grep -q 'stub server on' "$work/stub.log" && break; sleep 0.1; done
port="$(sed -n 's#^stub server on http://127.0.0.1:##p' "$work/stub.log")"
[ -n "$port" ] || { echo "stub server did not start" >&2; exit 1; }

cd "$here"
rm -rf "app/build/outputs/androidTest-results/connected/$variant"
./gradlew "$task" "-PvgBaseUrl=http://10.0.2.2:$port" -PvgForceCheckOnStart=true ${extra[@]+"${extra[@]}"} "$@"

# A crashed instrumentation run can still end the Gradle build green, so read the result files.
python3 -I - "app/build/outputs/androidTest-results/connected/$variant" <<'PY'
import glob, sys
import xml.etree.ElementTree as ET
files = glob.glob(sys.argv[1] + "/**/TEST-*.xml", recursive=True)
cases = [c for f in files for c in ET.parse(f).getroot().iter("testcase")]
bad = [c.get("name") for c in cases if c.find("failure") is not None or c.find("error") is not None or c.get("name") == "testRunFailed"]
print(f"smoke: {len(cases)} cases, {len(bad)} failed")
sys.exit(1 if bad or len(cases) < 2 else 0)
PY
