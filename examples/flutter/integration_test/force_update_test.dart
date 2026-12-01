import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:versionfloor_example/app.dart';

const _forceUpdate = {
  'status': 'force_update',
  'revision': 42,
  'rule_id': 'rul_01JD3K8Q7M2X9V4B6N5C1H0TZB',
  'prompt_key': 'rul_01JD3K8Q7M2X9V4B6N5C1H0TZB:2.1.0',
  'update': {
    'store_url': 'https://apps.apple.com/app/id123456789',
    'latest_version': '2.1.0',
    'title': 'Update required',
    'message': 'Please update to continue.',
    'primary_label': 'Update',
    'secondary_label': null,
    'reprompt_after_seconds': null,
  },
  'maintenance': null,
  'cache': {'ttl_seconds': 300, 'stale_if_error_seconds': 86400},
  'server_time': '2026-11-11T10:00:00Z',
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the force update dialog shows and scrim tap and back do not remove it', (
    tester,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(_forceUpdate));
      await request.response.close();
    });

    runExample(
      baseUrl: 'http://127.0.0.1:${server.port}',
      appKey: 'vf_pub_integration${DateTime.now().millisecondsSinceEpoch}',
      appVersion: '1.0.0',
    );
    for (var i = 0; i < 100 && find.text('Update required').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Please update to continue.'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);

    await tester.tapAt(const Offset(4, 4));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Update required'), findsOneWidget);
  });
}
