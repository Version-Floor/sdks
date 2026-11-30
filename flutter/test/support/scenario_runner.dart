import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/src/cache_record.dart';
import 'package:versionfloor/src/decision_client.dart';
import 'package:versionfloor/src/interfaces.dart';
import 'package:versionfloor/src/models.dart';
import 'package:versionfloor/src/state_machine.dart';

import 'fakes.dart';

const _status = {
  'ok': VfStatus.ok,
  'soft_update': VfStatus.softUpdate,
  'force_update': VfStatus.forceUpdate,
  'maintenance': VfStatus.maintenance,
};

const _source = {
  'network': VfSource.network,
  'cache': VfSource.cache,
  'stale_cache': VfSource.staleCache,
  'fallback': VfSource.fallback,
};

/// Loads every scenario file; an empty directory is an error.
List<Map<String, Object?>> loadScenarios(Directory dir) {
  final files = dir.existsSync()
      ? (dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];
  if (files.isEmpty) throw StateError('No scenario files in ${dir.path}');
  return [for (final f in files) jsonDecode(f.readAsStringSync()) as Map<String, Object?>];
}

Future<void> runScenario(Map<String, Object?> scenario, Directory fixtures) async {
  final raw = scenario['request_key']! as Map<String, Object?>;
  final key = VfRequestKey(
    appKey: raw['app_key']! as String,
    platform: raw['platform']! as String,
    version: raw['version']! as String,
    build: raw['build'] as String?,
  );
  final clock = VirtualClock();
  final transport = ScriptedTransport();
  final storage = MemoryStorage();
  final errors = <Object>[];
  final machine = VfStateMachine(
    appKey: key.appKey,
    clock: clock,
    storage: storage,
    client: VfDecisionClient(
      transport: transport,
      clock: clock,
      baseUrl: 'https://check.example.test',
      timeout: const Duration(seconds: 5),
    ),
    reporter: VfReporter(VfLogLevel.none, (e, s) => errors.add(e)),
    requestKey: key,
    osVersion: scenario['os_version']! as String,
  );
  expect(machine.decision.value.status, VfStatus.ok);
  expect(machine.decision.value.source, VfSource.fallback);

  var current = key;
  for (final step in (scenario['steps']! as List<Object?>).cast<Map<String, Object?>>()) {
    clock.now = step['at_ms']! as int;
    final event = step['event']! as Map<String, Object?>;
    final type = event['type']! as String;
    if (type == 'clock_set') continue;

    final servedBodies = <Map<String, Object?>?>[];
    transport.script.clear();
    transport.requests.clear();
    clock.delays.clear();
    for (final o in (step['network']! as List<Object?>).cast<Map<String, Object?>>()) {
      switch (o['type']) {
        case 'response':
          final bytes = File('${fixtures.path}/${o['fixture']}').readAsBytesSync();
          transport.script.add(VfTransportResponse(o['status']! as int, Uint8List.fromList(bytes)));
          servedBodies.add(_tryJson(bytes));
        case 'http':
          transport.script.add(VfTransportResponse(o['status']! as int, Uint8List(0)));
        case 'timeout':
          transport.script.add(const VfTransportTimeout());
        case 'network_error':
          transport.script.add(const VfTransportNetworkError());
        default:
          throw StateError('Unknown network outcome type: ${o['type']}');
      }
    }
    final scripted = transport.script.length;

    final VfDecision decision;
    switch (type) {
      case 'check':
        decision = await machine.check(force: event['force'] == true);
      case 'foreground':
        decision = await machine.check();
      case 'version_changed':
        current = current.copyWith(
          version: event['version']! as String,
          build: event['build'] as String?,
        );
        machine.requestKey = current;
        decision = await machine.check();
      case 'dismiss_soft':
        decision = await machine.dismissSoft();
      default:
        throw StateError('Unknown event type: $type');
    }

    final expect_ = step['expect']! as Map<String, Object?>;
    final where = '${scenario['id']} at ${step['at_ms']} ($type)';
    expect(decision.status, _status[expect_['status']], reason: 'status, $where');
    expect(decision.source, _source[expect_['source']], reason: 'source, $where');
    expect(decision.shouldPrompt, expect_['shouldPrompt'], reason: 'shouldPrompt, $where');
    expect(transport.script, isEmpty, reason: 'unconsumed network outcomes, $where');
    expect(
      transport.requests.length,
      scripted,
      reason: 'transport calls vs scripted outcomes, $where',
    );
    expect(
      clock.delays,
      scripted == 2 ? [const Duration(milliseconds: 500)] : isEmpty,
      reason: 'one 500 ms backoff before the retry, $where',
    );

    for (final r in transport.requests) {
      final q = r.uri.queryParameters;
      expect(r.uri.path, '/v1/apps/${key.appKey}/decision', reason: where);
      expect(q['platform'], current.platform, reason: where);
      expect(q['version'], current.version, reason: where);
      expect(q['build'], current.build, reason: where);
      expect(q['os_version'], scenario['os_version'], reason: where);
    }

    if (type != 'dismiss_soft' &&
        decision.source == VfSource.network &&
        decision.status != VfStatus.ok) {
      final body = servedBodies.last!;
      final texts = decision.update != null
          ? (body['update']! as Map<String, Object?>)
          : (body['maintenance']! as Map<String, Object?>);
      final title = decision.update?.title ?? decision.maintenance!.title;
      final message = decision.update?.message ?? decision.maintenance!.message;
      expect(title, texts['title'], reason: 'title verbatim, $where');
      expect(message, texts['message'], reason: 'message verbatim, $where');
    }
  }
  expect(storage.data.keys.every((k) => k == storageKeyFor(key.appKey)), isTrue);
}

Map<String, Object?>? _tryJson(Uint8List bytes) {
  try {
    final v = jsonDecode(utf8.decode(bytes));
    return v is Map<String, Object?> ? v : null;
  } catch (_) {
    return null;
  }
}
