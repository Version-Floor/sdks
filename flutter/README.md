<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/Version-Floor/sdks/main/assets/header-dark.svg">
  <img alt="VersionFloor" src="https://raw.githubusercontent.com/Version-Floor/sdks/main/assets/header-light.svg" width="360">
</picture>

# VersionFloor for Flutter

Force update, soft update and maintenance mode for Flutter apps. The VersionFloor service decides; this package asks it, caches the answer and shows the screen.

- Pure Dart, no platform code. iOS and Android.
- Requires Flutter 3.38 and Dart 3.10.
- The server evaluates your rules. The package never parses or compares versions.

## Install

```sh
flutter pub add versionfloor
```

## Use

Configure once at start, then put `VersionFloorScope` in the app builder so the dialogs are drawn over the whole app, which stays visible behind a dim scrim:

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  VersionFloor.configure('vf_pub_your_app_key');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      builder: (context, child) => VersionFloorScope(child: child),
      home: const Scaffold(body: Center(child: Text('Hello'))),
    );
  }
}
```

The app key is a public identifier, not a secret. `CupertinoApp.builder` works the same way.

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

```dart
void configureWithOptions() {
  VersionFloor.configure(
    'vf_pub_your_app_key',
    options: VfOptions(
      baseUrl: vfExampleBaseUrl,
      requestTimeout: const Duration(seconds: 5),
      autoCheck: true,
      enabled: true,
      holdUntilFirstDecision: false,
      logLevel: VfLogLevel.warning,
      onError: (error, stackTrace) => debugPrint('versionfloor: $error'),
    ),
  );
}
```

## Headless use

Without the gate widget, listen to the decision and draw your own screens:

```dart
void listenHeadless() {
  VersionFloor.instance.decision.addListener(() {
    final decision = VersionFloor.instance.decision.value;
    if (decision.status == VfStatus.forceUpdate) {
      debugPrint('blocked: ${decision.update?.title}');
    }
  });
}
```

`VersionFloor.instance.check()` forces a new check. `openStore()`, `dismissSoftUpdate()`, `openMaintenanceLink()` and `reset()` are available on the instance.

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

The package sends the platform, app version, build, locale and OS version with the app key, and the header `X-VersionFloor-SDK`. It creates no device, user or install identifier. It stores the last decision and soft update dismissals on the device; `reset()` removes them. Details: [`PRIVACY.md`](../PRIVACY.md).
