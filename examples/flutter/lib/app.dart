import 'package:flutter/material.dart';
import 'package:versiongate/versiongate.dart';

/// Configures the SDK and starts the example. An empty [appVersion] reads the app's own.
void runExample({required String baseUrl, required String appKey, String appVersion = ''}) {
  if (baseUrl.isEmpty || appKey.isEmpty) {
    runApp(const _MissingConfig());
    return;
  }
  VersionGate.configure(
    appKey,
    options: VgOptions(
      baseUrl: baseUrl,
      appVersion: appVersion.isEmpty ? null : appVersion,
      logLevel: VgLogLevel.debug,
    ),
  );
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VersionGate example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      builder: (context, child) => VersionGateScope(child: child),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final gate = VersionGate.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('VersionGate example')),
      body: Center(
        child: ValueListenableBuilder<VgDecision>(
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
        body: Center(child: Text('Pass VG_BASE_URL and VG_APP_KEY with --dart-define.')),
      ),
    );
  }
}
