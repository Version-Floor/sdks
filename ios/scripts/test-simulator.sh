#!/bin/bash
# Runs the whole test suite, UIKit tests included, on an iOS Simulator with warnings as errors.
# Usage (from sdks/): ios/scripts/test-simulator.sh. Creates its own simulator and deletes it on exit.
# Env: VF_SIMULATOR_UDID runs on that existing simulator instead (never shut down or deleted).
set -euo pipefail
cd "$(dirname "$0")/../.."
# The platform download runs only on CI; a developer machine is never changed unasked.
if [ -n "${CI:-}" ] && ! xcrun simctl list runtimes available | grep -q 'iOS '; then xcodebuild -downloadPlatform iOS; fi
created=""
cleanup() {
  if [ -n "$created" ]; then
    xcrun simctl shutdown "$created" 2>/dev/null || true
    xcrun simctl delete "$created" 2>/dev/null || true
  fi
}
trap cleanup EXIT
sim="${VF_SIMULATOR_UDID:-}"
if [ -z "$sim" ]; then
  # Newest available iOS runtime and the first iPhone device type it supports.
  read -r runtime devtype < <(xcrun simctl list runtimes -j | python3 -I -c '
import json, sys
r = [x for x in json.load(sys.stdin)["runtimes"] if x["isAvailable"] and x["platform"] == "iOS"]
if not r: sys.exit("No iOS simulator runtime is available")
t = [d["identifier"] for d in r[-1]["supportedDeviceTypes"] if "iPhone" in d["name"]]
if not t: sys.exit("No iPhone device type is available")
print(r[-1]["identifier"], t[0])')
  sim="$(xcrun simctl create "vf-sdk-test-$$" "$devtype" "$runtime")"
  created="$sim"
fi
xcodebuild test -scheme VersionFloor -destination "id=$sim" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
