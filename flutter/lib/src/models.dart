import 'version.dart';

enum VfStatus { ok, softUpdate, forceUpdate, maintenance }

enum VfSource { network, cache, staleCache, fallback }

enum VfLogLevel { none, error, warning, info, debug }

typedef VfErrorHandler = void Function(Object error, StackTrace stackTrace);

/// Error passed to `onError` when a check fails for a reason that is not an exception.
class VfException implements Exception {
  const VfException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'VfException: $message';
}

/// The ten options of 06 section 3.
class VfOptions {
  const VfOptions({
    this.baseUrl = vfDefaultBaseUrl,
    this.appVersion,
    this.buildNumber,
    this.locale,
    this.requestTimeout = const Duration(seconds: 5),
    this.autoCheck = true,
    this.enabled = true,
    this.holdUntilFirstDecision = false,
    this.logLevel = VfLogLevel.warning,
    this.onError,
  });

  final String baseUrl;
  final String? appVersion;
  final String? buildNumber;
  final String? locale;
  final Duration requestTimeout;
  final bool autoCheck;
  final bool enabled;

  /// Stored here and honored by the gate widget.
  final bool holdUntilFirstDecision;
  final VfLogLevel logLevel;
  final VfErrorHandler? onError;
}

class VfUpdate {
  const VfUpdate({
    required this.storeUrl,
    required this.title,
    required this.message,
    this.latestVersion,
    this.primaryLabel,
    this.secondaryLabel,
    this.repromptAfterSeconds,
  });

  final String storeUrl;
  final String title;
  final String message;
  final String? latestVersion;
  final String? primaryLabel;
  final String? secondaryLabel;
  final int? repromptAfterSeconds;

  (String, String, String, String?, String?, String?, int?) get _fields =>
      (storeUrl, title, message, latestVersion, primaryLabel, secondaryLabel, repromptAfterSeconds);

  @override
  bool operator ==(Object other) => other is VfUpdate && other._fields == _fields;

  @override
  int get hashCode => _fields.hashCode;
}

class VfMaintenanceLink {
  const VfMaintenanceLink({required this.label, required this.url});

  final String label;
  final String url;

  @override
  bool operator ==(Object other) =>
      other is VfMaintenanceLink && other.label == label && other.url == url;

  @override
  int get hashCode => Object.hash(label, url);
}

class VfMaintenance {
  const VfMaintenance({required this.title, required this.message, this.endsAt, this.link});

  final String title;
  final String message;
  final DateTime? endsAt;
  final VfMaintenanceLink? link;

  @override
  bool operator ==(Object other) =>
      other is VfMaintenance &&
      other.title == title &&
      other.message == message &&
      other.endsAt == endsAt &&
      other.link == link;

  @override
  int get hashCode => Object.hash(title, message, endsAt, link);
}

class VfDecision {
  const VfDecision({
    required this.status,
    required this.source,
    required this.shouldPrompt,
    this.update,
    this.maintenance,
    this.revision,
    this.ruleId,
    this.fetchedAt,
  });

  /// Initial value, and the result of every failure path.
  static const VfDecision fallback = VfDecision(
    status: VfStatus.ok,
    source: VfSource.fallback,
    shouldPrompt: false,
  );

  final VfStatus status;
  final VfSource source;
  final bool shouldPrompt;
  final VfUpdate? update;
  final VfMaintenance? maintenance;
  final int? revision;
  final String? ruleId;
  final DateTime? fetchedAt;

  (VfStatus, VfSource, bool, VfUpdate?, VfMaintenance?, int?, String?, DateTime?) get _fields =>
      (status, source, shouldPrompt, update, maintenance, revision, ruleId, fetchedAt);

  @override
  bool operator ==(Object other) => other is VfDecision && other._fields == _fields;

  @override
  int get hashCode => _fields.hashCode;

  @override
  String toString() => 'VfDecision($status, $source, shouldPrompt: $shouldPrompt)';
}

/// The persisted identity of a request. `os_version` and `locale` are not part of it.
class VfRequestKey {
  const VfRequestKey({
    required this.appKey,
    required this.platform,
    required this.version,
    this.build,
  });

  final String appKey;
  final String platform;
  final String version;
  final String? build;

  VfRequestKey copyWith({required String version, String? build}) =>
      VfRequestKey(appKey: appKey, platform: platform, version: version, build: build);

  Map<String, Object?> toJson() => {
    'app_key': appKey,
    'platform': platform,
    'version': version,
    if (build != null) 'build': build,
  };

  static VfRequestKey? tryFromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final appKey = json['app_key'];
    final platform = json['platform'];
    final version = json['version'];
    final build = json['build'];
    if (appKey is! String || platform is! String || version is! String) return null;
    if (build != null && build is! String) return null;
    return VfRequestKey(
      appKey: appKey,
      platform: platform,
      version: version,
      build: build as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VfRequestKey &&
      other.appKey == appKey &&
      other.platform == platform &&
      other.version == version &&
      other.build == build;

  @override
  int get hashCode => Object.hash(appKey, platform, version, build);
}
