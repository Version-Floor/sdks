<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/Version-Floor/sdks/main/assets/header-dark.svg">
  <img alt="VersionFloor" src="https://raw.githubusercontent.com/Version-Floor/sdks/main/assets/header-light.svg" width="360">
</picture>

# VersionFloor for Flutter

## What it does

Force update, soft update and maintenance mode for Flutter, React Native, iOS and Android.

The VersionFloor service decides; this package asks it, caches the answer and shows the screen. It never parses or compares versions on the device.

## Requirements

- Flutter 3.38 or later and Dart 3.10 or later.
- iOS and Android. Pure Dart, no platform code.
- On Android, the `INTERNET` permission in `android/app/src/main/AndroidManifest.xml`. A new Flutter project declares it only for debug and profile builds, so a release build needs this line.

## Install

```sh command
flutter pub add versionfloor
```

## Configure with your app keys

Call `VersionFloor.configure` once at start. The testing key is used in debug builds (`kDebugMode`) and the production key in release builds. The app keys are public identifiers, not secrets. Your app has one key for Testing and one for Production, both on the Install tab. Store builds use Production.

```dart source="sdks/examples/flutter/lib/quickstart.dart#configure"
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:versionfloor/versionfloor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  VersionFloor.configure(
    kDebugMode
      ? '<YOUR_TESTING_APP_KEY>'
      : '<YOUR_PRODUCTION_APP_KEY>',
  );
  runApp(const MyApp());
}

// In MaterialApp or CupertinoApp:
//   builder: (context, child) => VersionFloorScope(child: child),
```

## Add the gate UI

Put `VersionFloorScope` in the `builder` of your `MaterialApp` or `CupertinoApp`. The dialogs are drawn over the whole app, which stays visible behind a dim scrim.

```dart source="sdks/examples/flutter/lib/quickstart.dart#gate"
return MaterialApp(
  builder: (context, child) => VersionFloorScope(child: child),
  home: const Scaffold(body: Center(child: Text('Hello'))),
);
```

## Verify the first check

Run a debug build with the testing key. The Install tab of your app changes from "Waiting for the first check" to "First check received" within a few seconds. To see a screen, publish a force update rule that matches your version to Testing.

## Custom UI with the headless API

Without the gate widget, listen to the decision and draw your own screens:

```dart source="sdks/examples/flutter/lib/quickstart.dart#headless"
VersionFloor.instance.decision.addListener(() {
  final decision = VersionFloor.instance.decision.value;
  if (decision.status == VfStatus.forceUpdate) {
    debugPrint('blocked: ${decision.update?.title}');
  }
});
```

`VersionFloor.instance.check(force: true)` asks the server now, while `check()` answers from a fresh cache without a request. `openStore()`, `dismissSoftUpdate()`, `openMaintenanceLink()` and `reset()` are available on the instance. To replace one default screen, see "Custom screens and theme" below.

## Links

- [Quickstart](https://versionfloor.com/docs/quickstart/flutter/)
- [Playground](https://versionfloor.com/playground/): try a decision without an app.
- [Licence](https://github.com/Version-Floor/sdks/blob/main/LICENSE): MIT.
- [Changelog](https://github.com/Version-Floor/sdks/blob/main/flutter/CHANGELOG.md)
- [Privacy](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md): what a check sends and stores.

## Set up with a coding agent

Paste this prompt into your own coding agent. It installs the SDK and tells you what it changed, and it never needs a secret key.
Replace both key placeholders with the keys shown on the Install tab of your app, or copy the prompt from the Install tab with your keys already filled in.

```text
Add VersionFloor force update to this Flutter app.

Facts about VersionFloor (do not change them):
- The server decides everything. The app never compares versions and never contains update rules. Do not write any version comparison, parsing or "is outdated" logic. The SDK reads the app version and build itself: do not pass or hardcode a version unless a step below says so. Let the SDK show its own screens.
- App keys are public identifiers and are safe in the app. Use the two keys below. Never ask me for, write down or search for a key that starts with vf_sec_; the SDK does not need it.
- The testing key is for debug builds and the production key for store builds, chosen by build mode in the snippet below.

This app in VersionFloor: iOS bundle ID not set, App Store ID not set, Android package not set. If this project's identifiers differ, stop and ask me before changing anything.

Steps:
1. Read the quickstart for Flutter: https://versionfloor.com/docs/quickstart/flutter/ . If you cannot fetch it, use the snippet here and the README inside the installed package.
2. Install:
flutter pub add versionfloor
3. Initialize exactly as below. Keep both keys; do not merge them into one.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:versionfloor/versionfloor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  VersionFloor.configure(
    kDebugMode
      ? '<YOUR_TESTING_APP_KEY>'
      : '<YOUR_PRODUCTION_APP_KEY>',
  );
  runApp(const MyApp());
}

// In MaterialApp or CupertinoApp:
//   builder: (context, child) => VersionFloorScope(child: child),
4. On Android, add <uses-permission android:name="android.permission.INTERNET"/> to android/app/src/main/AndroidManifest.xml. A new Flutter project declares it only for debug and profile builds, so without it a release build gets no decision and behaves as ok.
5. Do not call the VersionFloor decision API yourself with these keys, for example with curl. It would register a first check although no app ran.
6. Verify: run the project's type-check or build and fix errors you caused. Then run the app in a debug build on a simulator or emulator, so the SDK makes its own first check.
7. Tell me the files you changed, anything you were unsure about, and that the first check shows under Install in the VersionFloor dashboard, as "Testing" (debug builds).
Leave the changes uncommitted. Work on a new branch only if I ask.
```

## Options

Pass them as `VfOptions` to `VersionFloor.configure(appKey, options: ...)`.

| Option | Default | Meaning |
| --- | --- | --- |
| `baseUrl` | production decision host | Decision API host. An empty string uses the default. |
| `appVersion` | read from the platform | Overrides the app version. |
| `buildNumber` | read from the platform | Overrides the build number. |
| `locale` | device locale | Overrides the locale sent with the request. |
| `requestTimeout` | 5 seconds | Timeout of one request. |
| `autoCheck` | `true` | Check on configure and on every return to foreground. |
| `enabled` | `true` | When `false` the SDK does nothing and never blocks the app. |
| `holdUntilFirstDecision` | `false` | The gate withholds host content until the first decision or 2 seconds. |
| `logLevel` | `VfLogLevel.warning` | Log verbosity. |
| `onError` | none | Receives errors the SDK handled internally. |


## Custom screens and theme

All texts come from the server. The default screens take colors and type from the host theme; `VfTheme` overrides them, and each state can use its own builder:

```dart
Widget gateWithCustomBuilder(Widget? child) {
  return VersionFloorScope(
    theme: const VfTheme(accentColor: Colors.indigo),
    forceUpdateBuilder: (context, decision, actions) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: actions.openStore,
          child: Text(decision.update?.primaryLabel ?? 'Update'),
        ),
      ),
    ),
    child: child,
  );
}
```

`softUpdateBuilder` and `maintenanceBuilder` work the same way. The samples above are compiled from `example/lib`.

The maintenance end time is formatted with the host's `MaterialLocalizations`. Add `GlobalMaterialLocalizations.delegates` from `flutter_localizations` to your app for languages other than English.

## Failure behavior

- No cache and the request fails: the app runs normally (`VfSource.fallback`).
- Cache not expired: no request is made.
- Cache expired and the request fails: a cached force update stays for 24 hours and a cached maintenance for 15 minutes beyond the cache TTL (defaults, set per rule on the server). After that the app runs normally.
- A cached soft update or `ok` is not kept when a refresh fails.
- A malformed or unknown response counts as a failed request. The package never throws into your code.
- One request times out after 5 seconds and is retried once after 500 ms on a network error, timeout or 5xx.

The first check never blocks the first frame unless `holdUntilFirstDecision` is on, and then for at most 2 seconds.

## Privacy

The package sends the platform, app version, build, locale and OS version with the app key, and the header `X-VersionFloor-SDK`. It creates no device, user or install identifier. It stores the last decision and soft update dismissals on the device; `reset()` removes them. Details: [`PRIVACY.md`](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md).
