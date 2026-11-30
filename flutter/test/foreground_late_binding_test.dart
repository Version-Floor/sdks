import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/versionfloor.dart';

import 'support/fakes.dart';

void main() {
  tearDown(VersionFloor.resetForTesting);

  test('the resume listener attaches on the first check when the binding came late', () async {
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
    await Future<void>.delayed(Duration.zero);
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    transport.script
      ..add(respond(200, '{}'))
      ..add(respond(200, '{}'));
    await VersionFloor.instance.check();
    expect(transport.requests, hasLength(1));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(transport.requests, hasLength(2));
  });
}
