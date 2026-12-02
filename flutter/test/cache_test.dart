import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/src/cache_record.dart';
import 'package:versionfloor/src/decision_client.dart';
import 'package:versionfloor/src/interfaces.dart';
import 'package:versionfloor/src/models.dart';
import 'package:versionfloor/src/state_machine.dart';

import 'support/fakes.dart';

const _key = VfRequestKey(
  appKey: 'vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2',
  platform: 'android',
  version: '1.0.0',
  build: '10',
);

String fixture(String name) =>
    File('${contractDir.path}/fixtures/responses/$name').readAsStringSync();

class Rig {
  Rig({String? osVersion = '14'}) {
    machine = VfStateMachine(
      appKey: _key.appKey,
      clock: clock,
      storage: storage,
      client: VfDecisionClient(
        transport: transport,
        clock: clock,
        baseUrl: 'https://check.example.test',
        timeout: const Duration(seconds: 5),
      ),
      reporter: VfReporter(VfLogLevel.none, (e, s) => errors.add(e)),
      requestKey: _key,
      osVersion: osVersion,
    );
  }

  final clock = VirtualClock();
  final storage = MemoryStorage();
  final transport = ScriptedTransport();
  final errors = <Object>[];
  late final VfStateMachine machine;

  String get blob => storage.data[storageKeyFor(_key.appKey)]!;
}

void main() {
  test('a changed request key discards the record and clears storage', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    await rig.machine.check();
    rig.machine.requestKey = _key.copyWith(version: '1.0.1', build: '11');
    rig.transport.script.add(respond(200, fixture('ok.json')));
    final d = await rig.machine.check();
    expect((d.status, d.source), (VfStatus.ok, VfSource.network));
    expect(rig.transport.requests.length, 2);
  });

  test('a changed os_version alone keeps the record', () async {
    final rig = Rig(osVersion: '14')..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    rig.machine.osVersion = '15';
    final d = await rig.machine.check();
    expect(d.source, VfSource.cache);
    expect(rig.transport.requests.length, 1);
    expect(VfCacheRecord.tryDecode(rig.blob)!.key, _key);
  });

  test('os_version is sent on every request and is not stored', () async {
    final rig = Rig(osVersion: 'Version 17.4 (Build 21E213) extra long text')..clock.now = 1;
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await rig.machine.check();
    final sent = rig.transport.requests.single.uri.queryParameters['os_version']!;
    expect(sent.length, 32);
    expect(rig.blob, isNot(contains('os_version')));
  });

  test('clock rollback marks the record expired and refetches', () async {
    final rig = Rig()..clock.now = 10000000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    rig.clock.now = 5000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    final d = await rig.machine.check();
    expect(d.source, VfSource.network);
  });

  test('a corrupt blob counts as no record and is replaced', () async {
    final rig = Rig()..clock.now = 1000;
    rig.storage.data[storageKeyFor(_key.appKey)] = '{not json';
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    final d = await rig.machine.check();
    expect(d.source, VfSource.network);
    expect(VfCacheRecord.tryDecode(rig.blob), isNotNull);
    expect(rig.errors, isEmpty);
  });

  test('a blob with a wrong shape counts as no record', () {
    for (final blob in ['[]', '{"v":2}', '{"v":1,"key":{},"fetched_at":1,"dismissals":{}}']) {
      expect(VfCacheRecord.tryDecode(blob), isNull, reason: blob);
    }
  });

  test('a dismissal survives a failed check that clears a blocking record', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    await rig.machine.dismissSoft();
    rig.clock.now = 1000 + 700 * 1000;
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    await rig.machine.check();
    rig.clock.now += (300 + 86400) * 1000;
    rig.transport.script.addAll([respond(500), respond(500)]);
    final failed = await rig.machine.check();
    expect(failed.source, VfSource.fallback);
    final record = VfCacheRecord.tryDecode(rig.blob)!;
    expect(record.response, isNull);
    expect(record.dismissals, isNotEmpty);
  });

  test('a failed check clears a blocking record beyond its stale window', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    await rig.machine.check();
    rig.clock.now += (300 + 86400) * 1000;
    rig.transport.script.addAll([respond(500), respond(500)]);
    await rig.machine.check();
    expect(rig.storage.data, isEmpty);
  });

  test('a failed forced check keeps a fresh soft record', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    final before = rig.blob;
    rig.clock.now += 1000;
    rig.transport.script.add(respond(404));
    final failed = await rig.machine.check(force: true);
    expect(failed, VfDecision.fallback);
    expect(rig.blob, before);
    final next = await rig.machine.check();
    expect((next.status, next.source), (VfStatus.softUpdate, VfSource.cache));
  });

  test('dismissSoft changes nothing on a non-soft decision', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    await rig.machine.check();
    final before = rig.blob;
    final d = await rig.machine.dismissSoft();
    expect(d.status, VfStatus.forceUpdate);
    expect(rig.blob, before);
  });

  test('concurrent checks share one request', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    final results = await Future.wait([
      rig.machine.check(),
      rig.machine.check(force: true),
      rig.machine.check(),
    ]);
    expect(rig.transport.requests.length, 1);
    expect(results.toSet().length, 1);
  });

  test('a forced check joining a check answered from cache still fetches', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    final results = await Future.wait([rig.machine.check(), rig.machine.check(force: true)]);
    expect(rig.transport.requests.length, 2);
    expect((results[1].status, results[1].source), (VfStatus.forceUpdate, VfSource.network));
  });

  test('reset deletes the record, restores fallback and starts no request', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    await rig.machine.dismissSoft();
    await rig.machine.reset();
    expect(rig.storage.data, isEmpty);
    expect(rig.machine.decision.value, VfDecision.fallback);
    expect(rig.transport.requests.length, 1);
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    final d = await rig.machine.check();
    expect((d.source, d.shouldPrompt), (VfSource.network, true));
  });

  test('a reset during a dismissal write is not overwritten by the dismissal result', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    await rig.machine.check();
    rig.storage.writeGate = Completer<void>();
    final dismissal = rig.machine.dismissSoft();
    await Future<void>.delayed(Duration.zero);
    final reset = rig.machine.reset();
    rig.storage.writeGate!.complete();
    await dismissal;
    await reset;
    expect(rig.machine.decision.value, VfDecision.fallback);
    expect(rig.storage.data, isEmpty);
  });

  test('a reset during a check discards that check result', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.gate = Completer<void>();
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    final pending = rig.machine.check();
    await Future<void>.delayed(Duration.zero);
    await rig.machine.reset();
    rig.transport.gate!.complete();
    final d = await pending;
    expect(d, VfDecision.fallback);
    expect(rig.storage.data, isEmpty);
  });

  test('storage failures never throw and reach onError', () async {
    final rig = Rig()..clock.now = 1000;
    rig.storage.failReads = true;
    rig.storage.failWrites = true;
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    final d = await rig.machine.check();
    expect(d.status, VfStatus.forceUpdate);
    expect(rig.errors, isNotEmpty);
    await rig.machine.dismissSoft();
    await rig.machine.reset();
  });

  test('transport failures never throw and reach onError', () async {
    final rig = Rig()..clock.now = 1000;
    rig.transport.script.addAll([const VfTransportTimeout(), const VfTransportNetworkError()]);
    final d = await rig.machine.check();
    expect(d, VfDecision.fallback);
    expect(rig.errors.single.toString(), contains('Network error'));
  });

  test('disabled does no IO', () async {
    final rig = Rig();
    final machine = VfStateMachine(
      appKey: _key.appKey,
      clock: rig.clock,
      storage: rig.storage,
      client: VfDecisionClient(
        transport: rig.transport,
        clock: rig.clock,
        baseUrl: 'https://check.example.test',
        timeout: const Duration(seconds: 5),
      ),
      reporter: VfReporter(VfLogLevel.none, null),
      enabled: false,
      requestKey: _key,
    );
    expect(await machine.check(), VfDecision.fallback);
    expect(rig.storage.calls, isEmpty);
    expect(rig.transport.requests, isEmpty);
  });
}
