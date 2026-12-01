# VersionFloor bare React Native example

React Native 0.77.3 app from the community CLI. It uses `react-native-device-info` and AsyncStorage. Base URL and app key live in `src/config.ts` (Android emulator `10.0.2.2`, iOS simulator `127.0.0.1`, port 8796).

```sh
pnpm --dir sdks install && pnpm --dir sdks --filter @versionfloor/react-native run build
node sdks/tools/stub-server.mjs --port 8796 --fixture force_update
cd sdks/examples/react-native && pnpm exec react-native start     # Metro on 8081
(cd ios && pod install) && pnpm exec react-native run-ios          # or run-android
```

pnpm needs `@react-native/gradle-plugin` and `@react-native/codegen` as direct dev dependencies for the Android build, and `metro.config.js` watches the workspace store. In a dev build, each missing optional Expo module logs "Requiring unknown module undefined" (a LogBox error on Android) that the SDK catches; a release build is not affected (see `sdks/PARITY.md`). Metro serves port 8081 here because the Android debug build looks for it at `10.0.2.2:8081`.
