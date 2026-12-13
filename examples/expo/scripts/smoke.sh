#!/usr/bin/env bash
# Usage: smoke.sh <android|ios>. Needs a booted emulator or simulator that this session owns
# (ANDROID_SERIAL for android, SIM_UDID for ios, required), maestro, and a prebuilt debug app (built on demand).
# ANDROID_ABI picks the native ABI of the Android build (default arm64-v8a, x86_64 for a CI emulator).
set -euo pipefail

PLATFORM="${1:-}"
case "$PLATFORM" in android | ios) ;; *) echo "usage: $0 <android|ios>" >&2; exit 2 ;; esac

HERE="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
APP_ID=com.versionfloor.example.expo
SCHEME=exp+versionfloor-expo-example
APP_KEY=vf_pub_abcdefghijklmnopqrstuvwx

free_port() { node -e "const s=require('net').createServer().listen(0,'127.0.0.1',()=>{console.log(s.address().port);s.close()})"; }
STUB_PORT="${STUB_PORT:-$(free_port)}"
METRO_PORT="${METRO_PORT:-$(free_port)}"

if [ "$PLATFORM" = android ]; then HOST=10.0.2.2; else HOST=127.0.0.1; fi
STUB_URL="http://127.0.0.1:$STUB_PORT"
DEV_LINK="$SCHEME://expo-development-client/?url=$(node -p "encodeURIComponent('http://$HOST:$METRO_PORT')")"

PIDS=()
cleanup() {
  for pid in "${PIDS[@]:-}"; do
    [ -n "$pid" ] && pkill -P "$pid" 2>/dev/null || true
    [ -n "$pid" ] && kill "$pid" 2>/dev/null || true
  done
  for port in "$STUB_PORT" "$METRO_PORT"; do
    pids="$(lsof -nP -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null || true)"
    [ -n "$pids" ] && kill $pids 2>/dev/null || true
  done
}
trap cleanup EXIT

# Short ttl so the foreground check after the fixture switch reaches the network.
node "$ROOT/tools/stub-server.mjs" --port "$STUB_PORT" --fixture force_update --ttl 2 --print-headers > "${STUB_LOG:-/dev/null}" &
PIDS+=($!)

cd "$HERE"
# The app imports the built package and lib/ is not committed.
pnpm --filter @versionfloor/react-native build
if [ "$PLATFORM" = android ]; then
  : "${ANDROID_SERIAL:?set ANDROID_SERIAL to the emulator serial this session owns}"
  ADB=(adb -s "$ANDROID_SERIAL")
  "${ADB[@]}" shell pm list packages "$APP_ID" | grep -q "$APP_ID" || {
    [ -d "$HERE/android" ] || pnpm exec expo prebuild --platform android --no-install
    (cd android && ./gradlew app:assembleDebug -PreactNativeArchitectures="${ANDROID_ABI:-arm64-v8a}")
    "${ADB[@]}" install -r android/app/build/outputs/apk/debug/app-debug.apk
  }
else
  : "${SIM_UDID:?set SIM_UDID to the simulator this session owns}"
  xcrun simctl get_app_container "$SIM_UDID" "$APP_ID" >/dev/null 2>&1 || {
    [ -d "$HERE/ios" ] || pnpm exec expo prebuild --platform ios --no-install
    pnpm exec expo run:ios --no-bundler --device "$SIM_UDID"
  }
fi

EXPO_PUBLIC_VF_BASE_URL="http://$HOST:$STUB_PORT" EXPO_PUBLIC_VF_APP_KEY="$APP_KEY" \
  pnpm exec expo start --dev-client --port "$METRO_PORT" --host localhost &
PIDS+=($!)
for _ in $(seq 1 60); do
  curl -fs "http://127.0.0.1:$METRO_PORT/status" 2>/dev/null | grep -q running && break
  sleep 1
done

if [ "$PLATFORM" = android ]; then UDID="$ANDROID_SERIAL"; else UDID="$SIM_UDID"; fi
[ "$PLATFORM" = android ] && "${ADB[@]}" reverse "tcp:$METRO_PORT" "tcp:$METRO_PORT" >/dev/null || true

maestro --udid "$UDID" test \
  -e DEV_LINK="$DEV_LINK" -e STUB_URL="$STUB_URL" -e PLATFORM="$PLATFORM" .maestro/force-update.yaml
