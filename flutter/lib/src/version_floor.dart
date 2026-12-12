import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'decision_client.dart';
import 'interfaces.dart';
import 'models.dart';
import 'platform/environment.dart';
import 'platform/http_transport.dart';
import 'platform/shared_preferences_storage.dart';
import 'platform/url_launcher_opener.dart';
import 'response.dart';
import 'state_machine.dart';
import 'version.dart';

/// Entry point of the SDK. Public methods never throw.
class VersionFloor {
  VersionFloor._();

  /// The single SDK instance.
  static final VersionFloor instance = VersionFloor._();

  VfStateMachine? _machine;
  VfReporter _reporter = VfReporter(VfLogLevel.warning, null);
  VfOptions _options = const VfOptions();
  VfEnvironment? _environment;
  VfUrlOpener _urlOpener = const UrlLauncherOpener();
  Future<void>? _prepared;
  AppLifecycleListener? _lifecycle;
  bool _bindingLogged = false;
  final ValueNotifier<bool> _firstResolved = ValueNotifier(false);
  final ValueNotifier<VfDecision> _decision = ValueNotifier(VfDecision.fallback);

  /// Call once at app start. A second call is ignored and logged. No IO before it returns.
  static void configure(String appKey, {VfOptions options = const VfOptions()}) {
    instance._configure(appKey, options, const VfDependencies());
  }

  @visibleForTesting
  /// Like [configure] with replaceable parts, for tests.
  static void configureForTesting(
    String appKey, {
    VfOptions options = const VfOptions(),
    VfDependencies dependencies = const VfDependencies(),
  }) {
    instance._configure(appKey, options, dependencies);
  }

  @visibleForTesting
  /// Clears the instance so tests can configure again.
  static void resetForTesting() {
    instance._decision.value = VfDecision.fallback;
    instance._lifecycle?.dispose();
    instance._lifecycle = null;
    instance._bindingLogged = false;
    instance._machine = null;
    instance._prepared = null;
    instance._firstResolved.value = false;
  }

  void _configure(String appKey, VfOptions options, VfDependencies deps) {
    if (_machine != null) {
      _reporter.log(VfLogLevel.warning, 'configure() was already called; ignoring this call');
      return;
    }
    try {
      _options = options;
      _reporter = VfReporter(options.logLevel, options.onError);
      _environment = deps.environment ?? PlatformEnvironment();
      _urlOpener = deps.urlOpener ?? const UrlLauncherOpener();
      final clock = deps.clock ?? const SystemClock();
      final machine = VfStateMachine(
        appKey: appKey,
        clock: clock,
        storage: deps.storage ?? SharedPreferencesStorage(),
        client: VfDecisionClient(
          transport: deps.transport ?? HttpVfTransport(),
          clock: clock,
          baseUrl: options.baseUrl.isEmpty ? vfDefaultBaseUrl : options.baseUrl,
          timeout: options.requestTimeout,
        ),
        reporter: _reporter,
        enabled: options.enabled,
      );
      machine.decision.addListener(() {
        if (identical(_machine, machine)) _decision.value = machine.decision.value;
      });
      _machine = machine;
      _decision.value = VfDecision.fallback;
      unawaited(Future<void>.microtask(() => _listenForResume(machine)));
      if (options.autoCheck) unawaited(Future<void>.microtask(check));
    } catch (e, s) {
      _reporter.report(e, s);
    }
  }

  /// Checks on every transition to foreground (06 section 4), with or without the scope widget.
  void _listenForResume(VfStateMachine machine) {
    if (!identical(_machine, machine) || _lifecycle != null) return;
    try {
      _lifecycle = AppLifecycleListener(onResume: () => unawaited(check()));
    } catch (_) {
      if (_bindingLogged) return;
      _bindingLogged = true;
      _reporter.log(VfLogLevel.info, 'No widgets binding yet; foreground checks retry later');
    }
  }

  /// Current decision. `ok` with source `fallback` until the first check resolves.
  ValueListenable<VfDecision> get decision => _decision;

  /// Runs a check and returns the resulting decision. Concurrent calls share one request.
  /// With [force] the cached record is ignored.
  Future<VfDecision> check({bool force = false}) async {
    final machine = _machine;
    if (machine == null) {
      _reporter.log(VfLogLevel.warning, 'check() called before configure()');
      return VfDecision.fallback;
    }
    try {
      _listenForResume(machine);
      await _prepare(machine);
      return await machine.check(force: force);
    } catch (e, s) {
      _reporter.report(e, s);
      return VfDecision.fallback;
    } finally {
      if (identical(_machine, machine)) _firstResolved.value = true;
    }
  }

  /// Opens the store page of the current update decision.
  Future<bool> openStore() async {
    final update = decision.value.update;
    if (update == null) return false;
    return _open(update.storeUrl);
  }

  /// Opens the maintenance link of the current decision, if any.
  Future<bool> openMaintenanceLink() async {
    final link = decision.value.maintenance?.link;
    if (link == null) return false;
    return _open(link.url);
  }

  /// Hides the current soft update and remembers the dismissal.
  Future<void> dismissSoftUpdate() async {
    await _machine?.dismissSoft();
  }

  /// Deletes the persisted record including dismissals. The next check fetches.
  Future<void> reset() async {
    await _machine?.reset();
  }

  Future<bool> _open(String url) async {
    try {
      final uri = allowedUri(url);
      if (uri == null) {
        _reporter.report(VfException('Refused to open a URL with a disallowed scheme'));
        return false;
      }
      return await _urlOpener.open(uri);
    } catch (e, s) {
      _reporter.report(e, s);
      return false;
    }
  }

  /// Detects platform, version, build, locale and OS version once; retried after a failure.
  Future<void> _prepare(VfStateMachine machine) {
    return _prepared ??= _detect(machine).catchError((Object e, StackTrace s) {
      _prepared = null;
      _reporter.report(e, s);
    });
  }

  Future<void> _detect(VfStateMachine machine) async {
    final env = _environment!;
    final platform = env.platform;
    if (platform == null) {
      _reporter.log(VfLogLevel.info, 'Unsupported platform; the SDK stays at ok');
      return;
    }
    var version = _options.appVersion;
    var build = _options.buildNumber;
    if (version == null || build == null) {
      final info = await env.packageInfo();
      version ??= info.version;
      build ??= info.build;
    }
    if (version.isEmpty) throw const VfException('App version is empty');
    machine
      ..locale = _options.locale ?? env.locale
      ..osVersion = env.osVersion
      ..requestKey = VfRequestKey(
        appKey: machine.appKey,
        platform: platform,
        version: version,
        build: build.isEmpty ? null : build,
      );
  }
}

/// Scope-only members. Not exported, so they are not public API.
extension VersionFloorInternals on VersionFloor {
  /// Retries the resume listener when the widgets binding was not ready at configure time.
  void ensureResumeListener() {
    final machine = _machine;
    if (machine != null) _listenForResume(machine);
  }

  /// Whether the gate widget should hold host content until the first decision.
  bool get holdUntilFirstDecision => _options.holdUntilFirstDecision;

  /// Turns true when the first check finishes, whatever its outcome.
  ValueListenable<bool> get firstResolved => _firstResolved;

  /// TTL of the last response in the decision; null before the first one.
  Duration? get cacheTtl {
    final seconds = _machine?.ttlSeconds;
    return seconds == null ? null : Duration(seconds: seconds);
  }
}
