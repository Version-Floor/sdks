# Changelog

## 0.1.1

- `pubspec.yaml` declares `platforms: android, ios`, so pub.dev no longer lists desktop as supported.

## 0.1.0

- First public pre-release (0.x). The default decision host is `https://check.versionfloor.com`.
- `VersionFloor.configure`, `VersionFloor.instance.check` and `decision`, the `VersionFloorScope` gate widget with default force update, soft update and maintenance screens, theming and per-state custom builders.
- All three default screens are dialogs over the dimmed app; force update and maintenance stay non-dismissible.
- An empty `baseUrl` uses the default decision host.
- Decisions come from the server; the package contains no rule logic and never compares versions.
- Fails open when the service is unreachable, unless a still-valid cached blocking decision exists.
- Dart only: no platform code. iOS and Android. Requires Flutter 3.38 and Dart 3.10.
