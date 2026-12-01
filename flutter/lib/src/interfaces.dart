import 'dart:typed_data';

import 'models.dart';

/// Source of time for the SDK.
abstract interface class VfClock {
  /// Current time in milliseconds since the epoch.
  int nowMs();

  /// Used only for the 500 ms retry backoff.
  Future<void> delay(Duration duration);
}

/// One decision API request.
class VfRequest {
  /// Creates a request.
  const VfRequest({required this.uri, required this.headers, required this.timeout});

  /// Full request URI including query.
  final Uri uri;

  /// Request headers.
  final Map<String, String> headers;

  /// Timeout of the request.
  final Duration timeout;
}

/// Result of a transport call: a response, a timeout or a network error.
sealed class VfTransportResult {
  const VfTransportResult();
}

/// The server answered.
final class VfTransportResponse extends VfTransportResult {
  /// Creates a response.
  const VfTransportResponse(this.status, this.body);

  /// HTTP status code.
  final int status;

  /// Response body bytes.
  final Uint8List body;
}

/// The request timed out.
final class VfTransportTimeout extends VfTransportResult {
  /// Creates a timeout result.
  const VfTransportTimeout();
}

/// The request failed before a response arrived.
final class VfTransportNetworkError extends VfTransportResult {
  /// Creates a network error result.
  const VfTransportNetworkError([this.cause]);

  /// The underlying error, when known.
  final Object? cause;
}

/// Performs decision API requests.
abstract interface class VfTransport {
  /// Never throws for a failed request: failures are returned as results.
  Future<VfTransportResult> get(VfRequest request);
}

/// Key-value storage for the decision record.
abstract interface class VfStorage {
  /// Reads the value of [key], or null.
  Future<String?> read(String key);

  /// Stores [value] under [key].
  Future<void> write(String key, String value);

  /// Removes [key].
  Future<void> remove(String key);
}

/// Opens URLs outside the app.
abstract interface class VfUrlOpener {
  /// Opens [url]; false when it could not be opened.
  Future<bool> open(Uri url);
}

/// Platform facts the SDK sends with a check.
abstract interface class VfEnvironment {
  /// `ios`, `android` or null on any other platform.
  String? get platform;

  /// Device locale tag, when known.
  String? get locale;

  /// Raw OS version string, null when unavailable.
  String? get osVersion;

  /// App version and build number of the host app.
  Future<({String version, String build})> packageInfo();
}

/// Replaceable parts of the SDK. Anything left null uses the platform implementation.
class VfDependencies {
  /// Creates the dependency set.
  const VfDependencies({
    this.clock,
    this.transport,
    this.storage,
    this.urlOpener,
    this.environment,
  });

  /// Replacement clock.
  final VfClock? clock;

  /// Replacement transport.
  final VfTransport? transport;

  /// Replacement storage.
  final VfStorage? storage;

  /// Replacement URL opener.
  final VfUrlOpener? urlOpener;

  /// Replacement environment.
  final VfEnvironment? environment;
}

/// Logs by level and forwards errors to `onError`; never throws.
class VfReporter {
  /// Creates a reporter.
  VfReporter(this.level, this.onError, {void Function(String message)? sink}) : _sink = sink;

  /// Current log level.
  VfLogLevel level;

  /// Receiver of handled errors.
  final VfErrorHandler? onError;
  final void Function(String message)? _sink;

  /// Logs [message] when [at] is within the level.
  void log(VfLogLevel at, String message) {
    if (level == VfLogLevel.none || at.index > level.index) return;
    try {
      (_sink ?? _defaultSink)('[versionfloor] $message');
    } catch (_) {}
  }

  /// Forwards [error] to the handler; never throws.
  void report(Object error, [StackTrace? stackTrace]) {
    log(VfLogLevel.error, '$error');
    final handler = onError;
    if (handler == null) return;
    try {
      handler(error, stackTrace ?? StackTrace.current);
    } catch (_) {}
  }

  static void _defaultSink(String message) {
    // ignore: avoid_print
    print(message);
  }
}
