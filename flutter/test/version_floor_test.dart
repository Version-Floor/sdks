import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:versionfloor/src/platform/environment.dart';
import 'package:versionfloor/src/platform/shared_preferences_storage.dart';
import 'package:versionfloor/src/response.dart';
import 'package:versionfloor/src/version.dart';
import 'package:versionfloor/versionfloor.dart';

import 'support/fakes.dart';

const _appKey = 'vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2';

String fixture(String name) =>
    File('${contractDir.path}/fixtures/responses/$name').readAsStringSync();

class Rig {
  Rig({VfOptions? options, FixedEnvironment? environment, bool configure = true}) {
    env = environment ?? FixedEnvironment();
    this.options =
        options ??
        VfOptions(
          baseUrl: 'https://check.example.test',
          autoCheck: false,
          logLevel: VfLogLevel.none,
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
  late final VfOptions options;

  void configureNow() {
    clock.now = 1000;
    VersionFloor.configureForTesting(
      _appKey,
      options: options,
      dependencies: VfDependencies(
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
  tearDown(VersionFloor.resetForTesting);

  test('an empty baseUrl uses the default host and a given one is kept', () async {
    for (final (base, host) in [
      ('', Uri.parse(vfDefaultBaseUrl).host),
      ('https://check.example.test', 'check.example.test'),
    ]) {
      final rig = Rig(
        options: VfOptions(baseUrl: base, autoCheck: false, logLevel: VfLogLevel.none),
      );
      rig.transport.script.add(respond(200, fixture('ok.json')));
      await VersionFloor.instance.check();
      expect(rig.transport.requests.single.uri.host, host);
      VersionFloor.resetForTesting();
    }
  });

  test('the public API never throws before configure', () async {
    final gate = VersionFloor.instance;
    expect(await gate.check(), VfDecision.fallback);
    expect(await gate.openStore(), isFalse);
    expect(await gate.openMaintenanceLink(), isFalse);
    await gate.dismissSoftUpdate();
    await gate.reset();
    expect(gate.decision.value, VfDecision.fallback);
  });

  test('configure returns before any storage read or network call starts', () async {
    final rig = Rig(
      configure: false,
      options: const VfOptions(baseUrl: 'https://check.example.test', logLevel: VfLogLevel.none),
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
      options: VfOptions(
        autoCheck: false,
        logLevel: VfLogLevel.warning,
        onError: (e, s) => logs.add('$e'),
      ),
    );
    final printed = <String>[];
    await runZoned(
      () async {
        VersionFloor.configureForTesting(
          'vf_pub_other0000000000000000',
          dependencies: VfDependencies(transport: rig.transport),
        );
      },
      zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => printed.add(line)),
    );
    expect(printed.single, contains('already called'));
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionFloor.instance.check();
    expect(rig.transport.requests.single.uri.path, contains(_appKey));
  });

  test('check publishes through the listenable and carries the decision fields', () async {
    final rig = Rig();
    rig.transport.script.add(respond(200, fixture('soft_update.json')));
    final seen = <VfDecision>[];
    VersionFloor.instance.decision.addListener(
      () => seen.add(VersionFloor.instance.decision.value),
    );
    expect(VersionFloor.instance.decision.value, VfDecision.fallback);
    final d = await VersionFloor.instance.check();
    expect(d.status, VfStatus.softUpdate);
    expect(d.source, VfSource.network);
    expect(d.shouldPrompt, isTrue);
    expect(d.revision, 42);
    expect(d.ruleId, 'rul_01JD3K8Q7M2X9V4B6N5C1H0TZA');
    expect(d.fetchedAt, DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true));
    expect(d.update?.storeUrl, 'https://apps.apple.com/app/id123456789');
    expect(seen, [d]);
    await VersionFloor.instance.dismissSoftUpdate();
    expect(VersionFloor.instance.decision.value.shouldPrompt, isFalse);
    expect(seen.length, 2);
  });

  test('requests carry version, build, locale and os_version from the environment', () async {
    final rig = Rig(
      environment: FixedEnvironment(osVersion: 'Version 17.4 (Build 21E213) tail extra'),
    );
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionFloor.instance.check();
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
    await VersionFloor.instance.check();
    expect(rig.transport.requests.single.uri.queryParameters.containsKey('os_version'), isFalse);
  });

  test('options override detection and skip package info', () async {
    final rig = Rig(
      options: VfOptions(
        baseUrl: 'https://check.example.test',
        appVersion: '9.9.9',
        buildNumber: '999',
        locale: 'de-DE',
        autoCheck: false,
        logLevel: VfLogLevel.none,
        onError: (e, s) {},
      ),
    );
    rig.transport.script.add(respond(200, fixture('ok.json')));
    await VersionFloor.instance.check();
    final q = rig.transport.requests.single.uri.queryParameters;
    expect((q['version'], q['build'], q['locale']), ('9.9.9', '999', 'de-DE'));
    expect(rig.env.packageInfoCalls, 0);
  });

  test('an unsupported platform stays at ok with no IO', () async {
    final rig = Rig(environment: FixedEnvironment(platform: null));
    expect(await VersionFloor.instance.check(), VfDecision.fallback);
    expect(rig.transport.requests, isEmpty);
    expect(rig.storage.calls, isEmpty);
  });

  test('enabled false stays at ok with no IO', () async {
    final rig = Rig(
      options: const VfOptions(enabled: false, autoCheck: false, logLevel: VfLogLevel.none),
    );
    expect(await VersionFloor.instance.check(), VfDecision.fallback);
    expect(rig.transport.requests, isEmpty);
    expect(rig.storage.calls, isEmpty);
  });

  test('concurrent check calls share one request', () async {
    final rig = Rig();
    rig.transport.script.add(respond(200, fixture('force_update.json')));
    final results = await Future.wait([
      VersionFloor.instance.check(),
      VersionFloor.instance.check(),
      VersionFloor.instance.check(force: true),
    ]);
    expect(rig.transport.requests.length, 1);
    expect(results.every((d) => d.status == VfStatus.forceUpdate), isTrue);
  });

  test('reset clears the decision and the next check fetches', () async {
    final rig = Rig();
    rig.transport.script.addAll([
      respond(200, fixture('force_update.json')),
      respond(200, fixture('force_update.json')),
    ]);
    await VersionFloor.instance.check();
    await VersionFloor.instance.reset();
    expect(VersionFloor.instance.decision.value, VfDecision.fallback);
    expect(rig.storage.data, isEmpty);
    expect(rig.transport.requests.length, 1);
    final d = await VersionFloor.instance.check();
    expect(d.source, VfSource.network);
    expect(rig.transport.requests.length, 2);
  });

  test('a throwing onError never reaches the host', () async {
    final rig = Rig(
      options: VfOptions(
        baseUrl: 'https://check.example.test',
        autoCheck: false,
        logLevel: VfLogLevel.none,
        onError: (e, s) => throw StateError('host bug'),
      ),
    );
    rig.storage.failReads = true;
    rig.transport.script.addAll([respond(500), respond(500)]);
    expect(await VersionFloor.instance.check(), VfDecision.fallback);
  });

  test('openStore and openMaintenanceLink go through the opener', () async {
    final rig = Rig();
    rig.transport.script.add(respond(200, fixture('force_update_custom_store_host.json')));
    await VersionFloor.instance.check();
    expect(await VersionFloor.instance.openStore(), isTrue);
    expect(rig.opener.opened.single.scheme, 'https');

    rig.transport.script.add(respond(200, fixture('maintenance_with_link.json')));
    await VersionFloor.instance.check(force: true);
    expect(await VersionFloor.instance.openMaintenanceLink(), isTrue);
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
    expect(await storage.read('versionfloor.v1.k'), isNull);
    await storage.write('versionfloor.v1.k', '{"a":1}');
    expect(await storage.read('versionfloor.v1.k'), '{"a":1}');
    await storage.remove('versionfloor.v1.k');
    expect(await storage.read('versionfloor.v1.k'), isNull);
    expect(SharedPreferencesAsync, isNotNull);
  });

  test('scope-only members are not public API', () {
    final dynamic gate = VersionFloor.instance;
    for (final probe in <Object? Function()>[
      () => gate.cacheTtl,
      () => gate.firstResolved,
      () => gate.holdUntilFirstDecision,
      () => gate.ensureResumeListener(),
    ]) {
      expect(probe, throwsNoSuchMethodError);
    }
  });
}
