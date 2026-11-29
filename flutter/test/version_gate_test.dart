import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:versiongate/src/platform/environment.dart';
import 'package:versiongate/src/platform/shared_preferences_storage.dart';
import 'package:versiongate/src/response.dart';
import 'package:versiongate/versiongate.dart';

import 'support/fakes.dart';

const _appKey = 'vg_pub_a1B2c3D4e5F6g7H8i9J0k1L2';

String fixture(String name) =>
    File('${contractDir.path}/fixtures/responses/$name').readAsStringSync();

class Rig {
  Rig({VgOptions? options, FixedEnvironment? environment, bool configure = true}) {
    env = environment ?? FixedEnvironment();
    this.options =
        options ??
        VgOptions(
          baseUrl: 'https://check.example.test',
          autoCheck: false,
          logLevel: VgLogLevel.none,
          onError: (e, s) => errors.add(e),
        );
    if (configure) configureNow();
  }

  final clock = VirtualClock();
  final storage = MemoryStorage();
  final transport = ScriptedTransport();
  final opener = RecordingOpener();
  final errors = <Object>[];
  late final FixedEnvironment env;
  late final VgOptions options;

  void configureNow() {
    clock.now = 1000;
    VersionGate.configureForTesting(
      _appKey,
      options: options,
      dependencies: VgDependencies(
        clock: clock,
        transport: transport,
        storage: storage,
        urlOpener: opener,
        environment: env,
      ),
    );
  }
}

void main() {
  tearDown(VersionGate.resetForTesting);

  test('the public API never throws before configure', () async {
    final gate = VersionGate.instance;
    expect(await gate.check(), VgDecision.fallback);
    expect(await gate.openStore(), isFalse);
    expect(await gate.openMaintenanceLink(), isFalse);
    await gate.dismissSoftUpdate();
    await gate.reset();
    expect(gate.decision.value, VgDecision.fallback);
  });

  test('configure returns before any storage read or network call starts', () async {
    final rig = Rig(
      configure: false,
      options: const VgOptions(baseUrl: 'https://check.example.test', logLevel: VgLogLevel.none),
    );
    rig.transport.script.add(respond(200, fixture('ok.json')));
    rig.configureNow();
    expect(rig.storage.calls, isEmpty);
    expect(rig.transport.requests, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(rig.transport.requests.length, 1);
    expect(rig.storage.calls, isNotEmpty);
  });

  test('autoCheck false starts nothing', () async {
    final rig = Rig();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(rig.transport.requests, isEmpty);
    expect(rig.storage.calls, isEmpty);
  });

  test('a second configure is ignored and logged', () async {
    final logs = <String>[];
    final rig = Rig(
      options: VgOptions(
        autoCheck: false,
        logLevel: VgLogLevel.warning,
        onError: (e, s) => logs.add('$e'),
      ),
    );
    final printed = <String>[];
    await runZoned(
      () async {
        VersionGate.configureForTesting(
          'vg_pub_other0000000000000000',
          dependencies: VgDependencies(transport: rig.transport),
        );
      },
      zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => printed.add(line)),
    );
    expect(printed.single, contains('already called'));
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionGate.instance.check();
    expect(rig.transport.requests.single.uri.path, contains(_appKey));
  });

  test('check publishes through the listenable and carries the decision fields', () async {
    final rig = Rig();
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    final seen = <VgDecision>[];
    VersionGate.instance.decision.addListener(() => seen.add(VersionGate.instance.decision.value));
    expect(VersionGate.instance.decision.value, VgDecision.fallback);
    final d = await VersionGate.instance.check();
    expect(d.status, VgStatus.softUpdate);
    expect(d.source, VgSource.network);
    expect(d.shouldPrompt, isTrue);
    expect(d.revision, 42);
    expect(d.ruleId, 'rul_01JD3K8Q7M2X9V4B6N5C1H0TZA');
    expect(d.fetchedAt, DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true));
    expect(d.update?.storeUrl, 'https://apps.apple.com/app/id123456789');
    expect(seen, [d]);
    await VersionGate.instance.dismissSoftUpdate();
    expect(VersionGate.instance.decision.value.shouldPrompt, isFalse);
    expect(seen.length, 2);
  });

  test('requests carry version, build, locale and os_version from the environment', () async {
    final rig = Rig(
      environment: FixedEnvironment(osVersion: 'Version 17.4 (Build 21E213) tail extra'),
    );
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionGate.instance.check();
    final q = rig.transport.requests.single.uri.queryParameters;
    expect(q['platform'], 'ios');
    expect(q['version'], '2.0.1');
    expect(q['build'], '57');
    expect(q['locale'], 'tr-TR');
    expect(q['os_version'], 'Version 17.4 (Build 21E213) tail');
    expect(q['os_version']!.length, 32);
  });

  test('os_version is omitted when the reader returns nothing', () async {
    final rig = Rig(environment: FixedEnvironment(osVersion: '  '));
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionGate.instance.check();
    expect(rig.transport.requests.single.uri.queryParameters.containsKey('os_version'), isFalse);
  });

  test('options override detection and skip package info', () async {
    final rig = Rig(
      options: VgOptions(
        baseUrl: 'https://check.example.test',
        appVersion: '9.9.9',
        buildNumber: '999',
        locale: 'de-DE',
        autoCheck: false,
        logLevel: VgLogLevel.none,
        onError: (e, s) {},
      ),
    );
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionGate.instance.check();
    final q = rig.transport.requests.single.uri.queryParameters;
    expect((q['version'], q['build'], q['locale']), ('9.9.9', '999', 'de-DE'));
    expect(rig.env.packageInfoCalls, 0);
  });

  test('an unsupported platform stays at ok with no IO', () async {
    final rig = Rig(environment: FixedEnvironment(platform: null));
    expect(await VersionGate.instance.check(), VgDecision.fallback);
    expect(rig.transport.requests, isEmpty);
    expect(rig.storage.calls, isEmpty);
  });

  test('enabled false stays at ok with no IO', () async {
    final rig = Rig(
      options: const VgOptions(enabled: false, autoCheck: false, logLevel: VgLogLevel.none),
    );
    expect(await VersionGate.instance.check(), VgDecision.fallback);
    expect(rig.transport.requests, isEmpty);
    expect(rig.storage.calls, isEmpty);
  });

  test('concurrent check calls share one request', () async {
    final rig = Rig();
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    final results = await Future.wait([
      VersionGate.instance.check(),
      VersionGate.instance.check(),
      VersionGate.instance.check(force: true),
    ]);
    expect(rig.transport.requests.length, 1);
    expect(results.every((d) => d.status == VgStatus.forceUpdate), isTrue);
  });

  test('reset clears the decision and the next check fetches', () async {
    final rig = Rig();
    rig.transport.script.addAll([
      respond(200, fixture('force_update.json')),
      respond(200, fixture('force_update.json')),
    ]);
    await VersionGate.instance.check();
    await VersionGate.instance.reset();
    expect(VersionGate.instance.decision.value, VgDecision.fallback);
    expect(rig.storage.data, isEmpty);
    expect(rig.transport.requests.length, 1);
    final d = await VersionGate.instance.check();
    expect(d.source, VgSource.network);
    expect(rig.transport.requests.length, 2);
  });

  test('a throwing onError never reaches the host', () async {
    final rig = Rig(
      options: VgOptions(
        baseUrl: 'https://check.example.test',
        autoCheck: false,
        logLevel: VgLogLevel.none,
        onError: (e, s) => throw StateError('host bug'),
      ),
    );
    rig.storage.failReads = true;
    rig.transport.script.addAll([respond(500), respond(500)]);
    expect(await VersionGate.instance.check(), VgDecision.fallback);
  });

  test('openStore and openMaintenanceLink go through the opener', () async {
    final rig = Rig();
    rig.transport.script.add(respond(200, fixture('force_update_custom_store_host.json')));
    await VersionGate.instance.check();
    expect(await VersionGate.instance.openStore(), isTrue);
    expect(rig.opener.opened.single.scheme, 'https');

    rig.transport.script.add(respond(200, fixture('maintenance_with_link.json')));
    await VersionGate.instance.check(force: true);
    expect(await VersionGate.instance.openMaintenanceLink(), isTrue);
    expect(rig.opener.opened.last.toString(), 'https://status.example.com');
  });

  test('only https, itms-apps and market URLs pass the open gate', () {
    for (final url in [
      'javascript:alert(1)',
      'intent://scan/#Intent;scheme=zxing;end',
      'file:///etc/passwd',
      'http://example.com',
      'data:text/html,hi',
      'tel:123',
      ' https://example.com',
      'https',
      '',
    ]) {
      expect(allowedUri(url), isNull, reason: url);
    }
    for (final url in [
      'https://a.example',
      'itms-apps://itunes.apple.com/app/id1',
      'market://details?id=a',
      'HTTPS://A.EXAMPLE',
    ]) {
      expect(allowedUri(url), isNotNull, reason: url);
    }
  });

  test('platform detection reads os_version through the injected reader', () {
    final env = PlatformEnvironment(osVersionReader: () => 'Version 17.4 (Build 21E213)');
    expect(env.osVersion, 'Version 17.4 (Build 21E213)');
    expect(PlatformEnvironment(osVersionReader: () => throw StateError('x')).osVersion, isNull);
  });

  test('the shared_preferences adapter round-trips and removes', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final storage = SharedPreferencesStorage();
    expect(await storage.read('versiongate.v1.k'), isNull);
    await storage.write('versiongate.v1.k', '{"a":1}');
    expect(await storage.read('versiongate.v1.k'), '{"a":1}');
    await storage.remove('versiongate.v1.k');
    expect(await storage.read('versiongate.v1.k'), isNull);
    expect(SharedPreferencesAsync, isNotNull);
  });
}
