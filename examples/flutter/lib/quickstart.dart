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

void localDevelopment() {
  // region local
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
