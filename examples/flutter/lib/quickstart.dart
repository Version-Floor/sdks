// Quickstart snippets shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// This file is not used by the example app.
// region configure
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
// endregion configure

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // region gate
    return MaterialApp(
      builder: (context, child) => VersionFloorScope(child: child),
      home: const Scaffold(body: Center(child: Text('Hello'))),
    );
    // endregion gate
  }
}

class ThemedApp extends StatelessWidget {
  const ThemedApp({super.key});

  @override
  Widget build(BuildContext context) {
    // region theme
    return MaterialApp(
      builder: (context, child) => VersionFloorScope(
        theme: VfTheme(
          logo: Image.asset('assets/logo.png', height: 48),
          backgroundColor: const Color(0xFF101828),
          textColor: Colors.white,
          accentColor: const Color(0xFF7C5CFF),
          onAccentColor: Colors.white,
          titleStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        child: child,
      ),
      home: const Scaffold(body: Center(child: Text('Hello'))),
    );
    // endregion theme
  }
}

class ReplacedScreenApp extends StatelessWidget {
  const ReplacedScreenApp({super.key});

  @override
  Widget build(BuildContext context) {
    // region builder
    return MaterialApp(
      builder: (context, child) => VersionFloorScope(
        maintenanceBuilder: (context, decision, actions) => Scaffold(
          body: Center(child: Text(decision.maintenance?.title ?? 'Back soon')),
        ),
        child: child,
      ),
      home: const Scaffold(body: Center(child: Text('Hello'))),
    );
    // endregion builder
  }
}

void localDevelopment() {
  // region local
  // From an Android emulator, use http://10.0.2.2:8788 instead of localhost.
  VersionFloor.configure(
    kDebugMode ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>',
    options: VfOptions(baseUrl: 'http://localhost:8788'),
  );
  // endregion local
}

void listenHeadless() {
  // region headless
  VersionFloor.instance.decision.addListener(() {
    final decision = VersionFloor.instance.decision.value;
    if (decision.status == VfStatus.forceUpdate) {
      debugPrint('blocked: ${decision.update?.title}');
    }
  });
  // endregion headless
}

Future<void> onOwnBackendOutage() async {
  // region check-force
  // Call this when your own backend reports an outage.
  await VersionFloor.instance.check(force: true);
  // endregion check-force
}
