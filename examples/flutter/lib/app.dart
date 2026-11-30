import 'package:flutter/material.dart';
import 'package:versionfloor/versionfloor.dart';

/// Configures the SDK and starts the example. An empty [appVersion] reads the app's own.
void runExample({required String baseUrl, required String appKey, String appVersion = ''}) {
  if (baseUrl.isEmpty || appKey.isEmpty) {
    runApp(const _MissingConfig());
    return;
  }
  VersionFloor.configure(
    appKey,
    options: VfOptions(
      baseUrl: baseUrl,
      appVersion: appVersion.isEmpty ? null : appVersion,
      logLevel: VfLogLevel.debug,
    ),
  );
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VersionFloor example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      builder: (context, child) => VersionFloorScope(child: child),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final gate = VersionFloor.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('VersionFloor example')),
      body: Center(
        child: ValueListenableBuilder<VfDecision>(
          valueListenable: gate.decision,
          builder: (context, decision, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Status: ${decision.status.name}'),
              Text('Source: ${decision.source.name}'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => gate.check(force: true),
                child: const Text('Check now'),
              ),
              TextButton(onPressed: gate.reset, child: const Text('Reset')),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(child: Text('Pass VF_BASE_URL and VF_APP_KEY with --dart-define.')),
      ),
    );
  }
}
