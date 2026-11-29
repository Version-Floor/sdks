import 'dart:typed_data';

import 'models.dart';

abstract interface class VgClock {
  int nowMs();

  /// Used only for the 500 ms retry backoff.
  Future<void> delay(Duration duration);
}

class VgRequest {
  const VgRequest({required this.uri, required this.headers, required this.timeout});

  final Uri uri;
  final Map<String, String> headers;
  final Duration timeout;
}

sealed class VgTransportResult {
  const VgTransportResult();
}

final class VgTransportResponse extends VgTransportResult {
  const VgTransportResponse(this.status, this.body);

  final int status;
  final Uint8List body;
}

final class VgTransportTimeout extends VgTransportResult {
  const VgTransportTimeout();
}

final class VgTransportNetworkError extends VgTransportResult {
  const VgTransportNetworkError([this.cause]);

  final Object? cause;
}

abstract interface class VgTransport {
  /// Never throws for a failed request: failures are returned as results.
  Future<VgTransportResult> get(VgRequest request);
}

abstract interface class VgStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

abstract interface class VgUrlOpener {
  Future<bool> open(Uri url);
}

abstract interface class VgEnvironment {
  /// `ios`, `android` or null on any other platform.
  String? get platform;
  String? get locale;

  /// Raw OS version string, null when unavailable.
  String? get osVersion;

  /// App version and build number of the host app.
  Future<({String version, String build})> packageInfo();
}

/// Replaceable parts of the SDK. Anything left null uses the platform implementation.
class VgDependencies {
  const VgDependencies({
    this.clock,
    this.transport,
    this.storage,
    this.urlOpener,
    this.environment,
  });

  final VgClock? clock;
  final VgTransport? transport;
  final VgStorage? storage;
  final VgUrlOpener? urlOpener;
  final VgEnvironment? environment;
}

/// Logs by level and forwards errors to `onError`; never throws.
class VgReporter {
  VgReporter(this.level, this.onError, {void Function(String message)? sink}) : _sink = sink;

  VgLogLevel level;
  final VgErrorHandler? onError;
  final void Function(String message)? _sink;

  void log(VgLogLevel at, String message) {
    if (level == VgLogLevel.none || at.index > level.index) return;
    try {
      (_sink ?? _defaultSink)('[versiongate] $message');
    } catch (_) {}
  }

  void report(Object error, [StackTrace? stackTrace]) {
    log(VgLogLevel.error, '$error');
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
