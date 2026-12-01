#!/bin/bash
# Runs the XCUITest smoke against tools/stub-server.mjs on a throwaway simulator.
# Extra arguments go to xcodebuild. Env: VF_DEVICE_TYPE picks the device type of the throwaway simulator. VF_SIMULATOR_UDID uses an existing booted-or-shutdown simulator instead of creating one (it is kept).
set -euo pipefail
export PATH="/Users/vbt/.nvm/versions/node/v26.13.1/bin:$PATH"
sdks="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$sdks"

stub_pid=""
created_udid=""
work="$(mktemp -d)"
cleanup() {
  if [ -n "$stub_pid" ]; then kill "$stub_pid" 2>/dev/null || true; wait "$stub_pid" 2>/dev/null || true; fi
  if [ -n "$created_udid" ]; then
    xcrun simctl shutdown "$created_udid" 2>/dev/null || true
    xcrun simctl delete "$created_udid" 2>/dev/null || true
  fi
  [ -f "$work/stub.log" ] && sort -u "$work/stub.log" | grep '^user-agent' || true
  rm -rf "$work"
}
trap cleanup EXIT

# Free port picked by the stub itself (--port 0), read back from its first output line.
node tools/stub-server.mjs --port 0 --fixture ok --print-headers > "$work/stub.log" &
stub_pid=$!
for _ in $(seq 1 50); do grep -q 'stub server on' "$work/stub.log" && break; sleep 0.1; done
stub_url="$(sed -n 's/^stub server on //p' "$work/stub.log")"
[ -n "$stub_url" ] || { echo "stub server did not start" >&2; exit 1; }

udid="${VF_SIMULATOR_UDID:-}"
if [ -z "$udid" ]; then
  runtime="$(xcrun simctl list runtimes -j | python3 -I -c 'import json,sys; r=[x for x in json.load(sys.stdin)["runtimes"] if x["isAvailable"] and x["platform"]=="iOS"]; print(r[-1]["identifier"])')"
  devtype="${VF_DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17}"
  udid="$(xcrun simctl create "vf-ui-smoke-$$" "$devtype" "$runtime")"
  created_udid="$udid"
fi
xcrun simctl bootstatus "$udid" -b >/dev/null

TEST_RUNNER_VG_STUB_URL="$stub_url" xcodebuild test \
  -project examples/ios/VersionFloorExample.xcodeproj -scheme VersionFloorExampleUITests \
  -destination "id=$udid" -derivedDataPath "$work/dd" "${@:--only-testing:VersionFloorExampleUITests}"
