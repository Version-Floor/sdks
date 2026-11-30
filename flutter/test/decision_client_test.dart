import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:versionfloor/src/decision_client.dart';
import 'package:versionfloor/src/models.dart';
import 'package:versionfloor/src/platform/http_transport.dart';
import 'package:versionfloor/src/version.dart';

import 'support/fakes.dart';

const _key = VfRequestKey(
  appKey: 'vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2',
  platform: 'ios',
  version: '2.0.1',
  build: '57',
);

final _ok = File('${contractDir.path}/fixtures/responses/force_update.json').readAsStringSync();

({VfDecisionClient client, List<http.BaseRequest> seen, VirtualClock clock}) build(
  Future<http.StreamedResponse> Function(http.BaseRequest) handler, {
  Duration timeout = const Duration(seconds: 5),
}) {
  final seen = <http.BaseRequest>[];
  final clock = VirtualClock();
  final client = VfDecisionClient(
    transport: HttpVfTransport(
      MockClient.streaming((request, body) {
        seen.add(request);
        return handler(request);
      }),
    ),
    clock: clock,
    baseUrl: 'https://check.example.test',
    timeout: timeout,
  );
  return (client: client, seen: seen, clock: clock);
}

http.StreamedResponse reply(int status, [String body = '']) =>
    http.StreamedResponse(Stream.value(utf8.encode(body)), status);

void main() {
  test('request has only the documented path, query and the single custom header', () async {
    final t = build((_) async => reply(200, _ok));
    final outcome = await t.client.fetch(_key, locale: 'tr-TR', osVersion: '17.4');
    expect(outcome.response, isNotNull);
    final req = t.seen.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/v1/apps/${_key.appKey}/decision');
    expect(req.url.queryParameters, {
      'platform': 'ios',
      'version': '2.0.1',
      'build': '57',
      'locale': 'tr-TR',
      'os_version': '17.4',
    });
    expect(req.headers, {'X-VersionFloor-SDK': 'flutter/$vfSdkVersion'});
  });

  test('the header version equals pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(pubspec)!.group(1);
    expect(vfSdkVersion, version);
  });

  test('values are URL-encoded raw strings, spaces as %20', () async {
    final t = build((_) async => reply(200, _ok));
    await t.client.fetch(
      _key.copyWith(version: '2.0 beta+1', build: null),
      osVersion: 'Version 17.4 (Build 21E213)',
    );
    final url = t.seen.single.url;
    expect(url.query, isNot(contains('+')));
    expect(url.query, contains('version=2.0%20beta%2B1'));
    expect(url.queryParameters['version'], '2.0 beta+1');
    expect(url.queryParameters['os_version'], 'Version 17.4 (Build 21E213)');
    expect(url.queryParameters.containsKey('build'), isFalse);
    expect(url.queryParameters.containsKey('locale'), isFalse);
  });

  test('os_version is trimmed, cut at 32 characters and omitted when empty', () {
    expect(normalizeOsVersion('  17.4 '), '17.4');
    expect(normalizeOsVersion('a' * 40), 'a' * 32);
    expect(normalizeOsVersion('   '), isNull);
    expect(normalizeOsVersion(''), isNull);
    expect(normalizeOsVersion(null), isNull);
    expect(normalizeOsVersion('${'a' * 31}\u{1F600}'), 'a' * 31);
  });

  for (final status in [500, 502, 503]) {
    test('HTTP $status is retried exactly once after 500 ms', () async {
      final t = build((_) async => reply(status));
      final outcome = await t.client.fetch(_key);
      expect(outcome.response, isNull);
      expect(t.seen.length, 2);
      expect(t.clock.delays, [const Duration(milliseconds: 500)]);
    });
  }

  for (final status in [400, 404, 429]) {
    test('HTTP $status is not retried', () async {
      final t = build((_) async => reply(status));
      await t.client.fetch(_key);
      expect(t.seen.length, 1);
      expect(t.clock.delays, isEmpty);
    });
  }

  test('a network error is retried once and a later success wins', () async {
    var calls = 0;
    final t = build((_) async {
      if (++calls == 1) throw const SocketException('down');
      return reply(200, _ok);
    });
    final outcome = await t.client.fetch(_key);
    expect(outcome.response?.status, VfStatus.forceUpdate);
    expect(t.seen.length, 2);
    expect(t.clock.delays, [const Duration(milliseconds: 500)]);
  });

  test('a timeout counts as a network error: one retry, then failure', () async {
    final t = build(
      (_) => Completer<http.StreamedResponse>().future,
      timeout: const Duration(milliseconds: 20),
    );
    final outcome = await t.client.fetch(_key);
    expect(outcome.response, isNull);
    expect(outcome.error, isA<VfException>());
    expect(t.seen.length, 2);
    expect(t.clock.delays, [const Duration(milliseconds: 500)]);
  });

  test('an invalid 200 body is a failure and is not retried', () async {
    final t = build((_) async => reply(200, 'not json'));
    final outcome = await t.client.fetch(_key);
    expect(outcome.response, isNull);
    expect(t.seen.length, 1);
  });

  test('a body over the cap is cut off and rejected', () async {
    final t = build((_) async => reply(200, 'x' * 200000));
    final outcome = await t.client.fetch(_key);
    expect(outcome.response, isNull);
    expect(t.seen.length, 1);
  });

  test('a transport that throws is treated as a network error', () async {
    final transport = ScriptedTransport();
    final client = VfDecisionClient(
      transport: transport,
      clock: VirtualClock(),
      baseUrl: 'https://check.example.test/',
      timeout: const Duration(seconds: 5),
    );
    final outcome = await client.fetch(_key);
    expect(outcome.response, isNull);
    expect(transport.requests.length, 2);
    expect(transport.requests.first.uri.toString(), startsWith('https://check.example.test/v1/'));
  });
}
