import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/src/models.dart';
import 'package:versionfloor/src/response.dart';

import 'support/fakes.dart';

const _wire = {
  'ok': VfStatus.ok,
  'soft_update': VfStatus.softUpdate,
  'force_update': VfStatus.forceUpdate,
  'maintenance': VfStatus.maintenance,
};

void main() {
  final dir = Directory('${contractDir.path}/fixtures/responses');
  final manifest =
      (jsonDecode(File('${dir.path}/manifest.json').readAsStringSync())
              as Map<String, Object?>)['fixtures']!
          as List<Object?>;

  test('the manifest lists every fixture file', () {
    final files = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n != 'manifest.json')
        .toSet();
    final listed = manifest.map((e) => (e! as Map<String, Object?>)['file']).toSet();
    expect(listed, files);
    expect(files, isNotEmpty);
  });

  for (final entry in manifest.cast<Map<String, Object?>>()) {
    final file = entry['file']! as String;
    final expected = entry['client_result']! as String;
    test('fixture $file parses as $expected', () {
      final parsed = VfResponse.tryParseBody(File('${dir.path}/$file').readAsBytesSync());
      if (expected == 'failure') {
        expect(parsed, isNull);
      } else {
        expect(parsed?.status, _wire[expected]);
      }
    });
  }

  test('javascript, intent and file store URLs are never accepted', () {
    for (final name in ['javascript', 'intent', 'file']) {
      final bytes = File('${dir.path}/hostile_url_$name.json').readAsBytesSync();
      expect(VfResponse.tryParseBody(bytes), isNull, reason: name);
    }
  });

  test('a hostile maintenance link is dropped but the maintenance status stays', () {
    final parsed = VfResponse.tryParseBody(
      File('${dir.path}/maintenance_hostile_link.json').readAsBytesSync(),
    );
    expect(parsed?.status, VfStatus.maintenance);
    expect(parsed?.maintenance?.link, isNull);
  });

  test('a response body of exactly 65,536 bytes is valid, one more is not', () {
    String padded(int total) {
      final base = jsonEncode({
        'status': 'ok',
        'cache': {'ttl_seconds': 60, 'stale_if_error_seconds': 0},
        'pad': '',
      });
      return base.replaceFirst('"pad":""', '"pad":"${'x' * (total - base.length)}"');
    }

    expect(VfResponse.tryParseBody(respond(200, padded(65536)).body), isNotNull);
    expect(VfResponse.tryParseBody(respond(200, padded(65537)).body), isNull);
  });

  test('cache numbers must be non-negative integers', () {
    String body(Object ttl, Object stale) =>
        '{"status":"ok","cache":{"ttl_seconds":$ttl,"stale_if_error_seconds":$stale}}';
    for (final bad in [('-1', '0'), ('1.5', '0'), ('"1"', '0'), ('1', 'null')]) {
      expect(VfResponse.tryParseBody(respond(200, body(bad.$1, bad.$2)).body), isNull);
    }
    expect(VfResponse.tryParseBody(respond(200, body('60.0', '0')).body)?.ttlSeconds, 60);
  });
}
