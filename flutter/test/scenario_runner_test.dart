import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';
import 'support/scenario_runner.dart';

void main() {
  final fixtures = Directory('${contractDir.path}/fixtures/responses');
  final scenarios = loadScenarios(Directory('${contractDir.path}/scenarios'));

  test('the kit has scenarios for every group', () {
    expect(scenarios.length, greaterThanOrEqualTo(14));
    final groups = scenarios.map((s) => s['group']).toSet();
    expect(groups.length, 14);
  });

  for (final scenario in scenarios) {
    test('scenario ${scenario['id']}', () => runScenario(scenario, fixtures));
  }

  group('runner strictness', () {
    final base = {
      'id': 'x',
      'request_key': {
        'app_key': 'vg_pub_a1B2c3D4e5F6g7H8i9J0k1L2',
        'platform': 'ios',
        'version': '1',
      },
      'os_version': '17.4',
    };

    test('fails on an empty directory', () {
      final dir = Directory.systemTemp.createTempSync('vg_empty');
      addTearDown(() => dir.deleteSync(recursive: true));
      expect(() => loadScenarios(dir), throwsStateError);
    });

    test('fails on an unknown event type', () {
      final s = {
        ...base,
        'steps': [
          {
            'at_ms': 1,
            'event': {'type': 'teleport'},
            'network': <Object>[],
            'expect': {'status': 'ok', 'source': 'fallback', 'shouldPrompt': false},
          },
        ],
      };
      expect(() => runScenario(s, fixtures), throwsStateError);
    });

    test('fails on an unknown outcome type', () {
      final s = {
        ...base,
        'steps': [
          {
            'at_ms': 1,
            'event': {'type': 'check'},
            'network': [
              {'type': 'meteor'},
            ],
            'expect': {'status': 'ok', 'source': 'fallback', 'shouldPrompt': false},
          },
        ],
      };
      expect(() => runScenario(s, fixtures), throwsStateError);
    });

    test('fails on an unconsumed outcome', () {
      final s = {
        ...base,
        'steps': [
          {
            'at_ms': 1,
            'event': {'type': 'dismiss_soft'},
            'network': [
              {'type': 'timeout'},
            ],
            'expect': {'status': 'ok', 'source': 'fallback', 'shouldPrompt': false},
          },
        ],
      };
      expect(() => runScenario(s, fixtures), throwsA(isA<TestFailure>()));
    });
  });
}
