import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/versionfloor.dart';

import 'support/fakes.dart';

void main() {
  tearDown(VersionFloor.resetForTesting);

  testWidgets('foreground checks run without the scope widget', (tester) async {
    final transport = ScriptedTransport();
    VersionFloor.configureForTesting(
      'vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2',
      options: const VfOptions(
        baseUrl: 'https://check.example.test',
        autoCheck: false,
        logLevel: VfLogLevel.none,
      ),
      dependencies: VfDependencies(
        clock: VirtualClock()..now = 1000,
        transport: transport,
        storage: MemoryStorage(),
        urlOpener: RecordingOpener(),
        environment: FixedEnvironment(),
      ),
    );
    await tester.pump();
    transport.script.add(respond(200, '{}'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(transport.requests, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(transport.requests, hasLength(1));
  });
}
