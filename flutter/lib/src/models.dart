import 'version.dart';

/// What the host app should show for the current decision.
enum VfStatus {
  /// Nothing to show.
  ok,

  /// An optional update is available.
  softUpdate,

  /// The installed version is blocked until the app is updated.
  forceUpdate,

  /// The service is under maintenance.
  maintenance,
}

/// Where a decision came from.
enum VfSource {
  /// A fresh response from the decision API.
  network,

  /// A cached response that is still within its TTL.
  cache,

  /// A cached response used after a failed check, within the stale window.
  staleCache,

  /// No usable response; the app is not blocked.
  fallback,
}

/// Verbosity of the SDK log, from silent to most detailed.
enum VfLogLevel {
  /// No logging.
  none,

  /// Errors only.
  error,

  /// Errors and warnings (default).
  warning,

  /// Adds informational messages.
  info,

  /// Adds debug messages.
  debug,
}

/// Callback for errors the SDK handled internally; it is never called with a thrown error.
typedef VfErrorHandler = void Function(Object error, StackTrace stackTrace);

/// Error passed to `onError` when a check fails for a reason that is not an exception.
class VfException implements Exception {
  /// Creates an exception with a [message] and an optional [cause].
  const VfException(this.message, [this.cause]);

  /// Human-readable description of the failure.
  final String message;

  /// The underlying error, when there is one.
  final Object? cause;

  @override
  String toString() => 'VfException: $message';
}

/// The ten options of 06 section 3.
class VfOptions {
  /// Creates the options; every value has a default.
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

  /// Decision API host. Defaults to the production host.
  final String baseUrl;

  /// Overrides the app version read from the platform.
  final String? appVersion;

  /// Overrides the build number read from the platform.
  final String? buildNumber;

  /// Overrides the device locale sent with the request.
  final String? locale;

  /// Timeout of one request. Defaults to 5 seconds.
  final Duration requestTimeout;

  /// Whether the SDK checks on configure and on every return to foreground. Defaults to true.
  final bool autoCheck;

  /// When false the SDK does nothing and never blocks the app. Defaults to true.
  final bool enabled;

  /// Stored here and honored by the gate widget.
  final bool holdUntilFirstDecision;

  /// Log verbosity. Defaults to [VfLogLevel.warning].
  final VfLogLevel logLevel;

  /// Called with errors the SDK handled internally.
  final VfErrorHandler? onError;
}

/// An available update and the texts to show for it.
class VfUpdate {
  /// Creates an update description.
  const VfUpdate({
    required this.storeUrl,
    required this.title,
    required this.message,
    this.latestVersion,
    this.primaryLabel,
    this.secondaryLabel,
    this.repromptAfterSeconds,
  });

  /// Store page to open for the update.
  final String storeUrl;

  /// Headline of the update screen.
  final String title;

  /// Body text of the update screen.
  final String message;

  /// Latest published version, when the server sends it.
  final String? latestVersion;

  /// Label of the primary button, when the server sends one.
  final String? primaryLabel;

  /// Label of the secondary button, when the server sends one.
  final String? secondaryLabel;

  /// Seconds after a dismissal before a soft update is shown again.
  final int? repromptAfterSeconds;

  (String, String, String, String?, String?, String?, int?) get _fields =>
      (storeUrl, title, message, latestVersion, primaryLabel, secondaryLabel, repromptAfterSeconds);

  @override
  bool operator ==(Object other) => other is VfUpdate && other._fields == _fields;

  @override
  int get hashCode => _fields.hashCode;
}

/// A support link shown on the maintenance screen.
class VfMaintenanceLink {
  /// Creates a maintenance link.
  const VfMaintenanceLink({required this.label, required this.url});

  /// Text of the link.
  final String label;

  /// Target of the link; only allowed schemes are kept.
  final String url;

  @override
  bool operator ==(Object other) =>
      other is VfMaintenanceLink && other.label == label && other.url == url;

  @override
  int get hashCode => Object.hash(label, url);
}

/// An active maintenance window and the texts to show for it.
class VfMaintenance {
  /// Creates a maintenance description.
  const VfMaintenance({required this.title, required this.message, this.endsAt, this.link});

  /// Headline of the maintenance screen.
  final String title;

  /// Body text of the maintenance screen.
  final String message;

  /// Expected end of the maintenance, when known.
  final DateTime? endsAt;

  /// Optional support link.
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

/// The outcome of a check: what to show and why.
class VfDecision {
  /// Creates a decision.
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

  /// What the host app should show.
  final VfStatus status;

  /// Where this decision came from.
  final VfSource source;

  /// Whether the update screen should be shown now (false after a dismissal).
  final bool shouldPrompt;

  /// Update details for soft and force updates.
  final VfUpdate? update;

  /// Maintenance details when [status] is [VfStatus.maintenance].
  final VfMaintenance? maintenance;

  /// Revision of the published configuration the server used.
  final int? revision;

  /// Id of the rule that produced the decision.
  final String? ruleId;

  /// When the response was fetched from the server.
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
  /// Creates a request key.
  const VfRequestKey({
    required this.appKey,
    required this.platform,
    required this.version,
    this.build,
  });

  /// Public app key of the app.
  final String appKey;

  /// Platform name sent to the API.
  final String platform;

  /// App version of the request.
  final String version;

  /// Build number of the request, when known.
  final String? build;

  /// Returns a copy with another version and build.
  VfRequestKey copyWith({required String version, String? build}) =>
      VfRequestKey(appKey: appKey, platform: platform, version: version, build: build);

  /// JSON form used for the stored record.
  Map<String, Object?> toJson() => {
    'app_key': appKey,
    'platform': platform,
    'version': version,
    if (build != null) 'build': build,
  };

  /// Parses the stored form; null when it is malformed.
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
