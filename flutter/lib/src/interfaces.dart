import 'dart:typed_data';

import 'models.dart';

abstract interface class VfClock {
  int nowMs();

  /// Used only for the 500 ms retry backoff.
  Future<void> delay(Duration duration);
}

class VfRequest {
  const VfRequest({required this.uri, required this.headers, required this.timeout});

  final Uri uri;
  final Map<String, String> headers;
  final Duration timeout;
}

sealed class VfTransportResult {
  const VfTransportResult();
}

final class VfTransportResponse extends VfTransportResult {
  const VfTransportResponse(this.status, this.body);

  final int status;
  final Uint8List body;
}

final class VfTransportTimeout extends VfTransportResult {
  const VfTransportTimeout();
}

final class VfTransportNetworkError extends VfTransportResult {
  const VfTransportNetworkError([this.cause]);

  final Object? cause;
}

abstract interface class VfTransport {
  /// Never throws for a failed request: failures are returned as results.
  Future<VfTransportResult> get(VfRequest request);
}

abstract interface class VfStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

abstract interface class VfUrlOpener {
  Future<bool> open(Uri url);
}

abstract interface class VfEnvironment {
  /// `ios`, `android` or null on any other platform.
  String? get platform;
  String? get locale;

  /// Raw OS version string, null when unavailable.
  String? get osVersion;

  /// App version and build number of the host app.
  Future<({String version, String build})> packageInfo();
}

/// Replaceable parts of the SDK. Anything left null uses the platform implementation.
class VfDependencies {
  const VfDependencies({
    this.clock,
    this.transport,
    this.storage,
    this.urlOpener,
    this.environment,
  });

  final VfClock? clock;
  final VfTransport? transport;
  final VfStorage? storage;
  final VfUrlOpener? urlOpener;
  final VfEnvironment? environment;
}

/// Logs by level and forwards errors to `onError`; never throws.
class VfReporter {
  VfReporter(this.level, this.onError, {void Function(String message)? sink}) : _sink = sink;

  VfLogLevel level;
  final VfErrorHandler? onError;
  final void Function(String message)? _sink;

  void log(VfLogLevel at, String message) {
    if (level == VfLogLevel.none || at.index > level.index) return;
    try {
      (_sink ?? _defaultSink)('[versionfloor] $message');
    } catch (_) {}
  }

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
