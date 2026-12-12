#!/bin/bash
# Runs the hosted presenter and host-sheet tests, then the XCUITest smoke, on one throwaway simulator.
# Env: VF_DEVICE_TYPE picks the device type. VF_SIMULATOR_UDID uses an existing simulator instead (it is kept).
set -euo pipefail
sdks="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$sdks"

created_udid=""
work="$(mktemp -d)"
cleanup() {
  if [ -n "$created_udid" ]; then
    xcrun simctl shutdown "$created_udid" 2>/dev/null || true
    xcrun simctl delete "$created_udid" 2>/dev/null || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT

udid="${VF_SIMULATOR_UDID:-}"
if [ -z "$udid" ]; then
  runtime="$(xcrun simctl list runtimes -j | python3 -I -c 'import json,sys; r=[x for x in json.load(sys.stdin)["runtimes"] if x["isAvailable"] and x["platform"]=="iOS"]; print(r[-1]["identifier"])')"
  devtype="${VF_DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17}"
  udid="$(xcrun simctl create "vf-example-tests-$$" "$devtype" "$runtime")"
  created_udid="$udid"
fi
xcrun simctl bootstatus "$udid" -b >/dev/null

xcodebuild test -project examples/ios/VersionFloorExample.xcodeproj -scheme VersionFloorExample \
  -destination "id=$udid" -derivedDataPath "$work/dd"
VF_SIMULATOR_UDID="$udid" examples/ios/scripts/ui-smoke.sh
