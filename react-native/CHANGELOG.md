# Changelog

## 0.1.0

First public pre-release (0.x). The default decision host is `https://check.versionfloor.com`.

- Core: configure, check, subscribe, reset and the state machine from the shared scenarios.
- React: `VersionFloorProvider`, `useVersionFloor` and default force update, soft update and maintenance screens with theming and custom render props. All three screens are dialogs over the app, and a render prop replaces the whole presentation (no card or scrim around its output).
- Adapters for `expo-application`, `expo-localization`, `react-native-device-info` and AsyncStorage, all optional peers.
- Builds: ESM, CommonJS and type declarations.
