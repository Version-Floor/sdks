import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../interfaces.dart';
import '../version.dart';

/// `VgTransport` over `package:http`. Reads at most one byte past the size cap.
class HttpVgTransport implements VgTransport {
  HttpVgTransport([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<VgTransportResult> get(VgRequest request) async {
    final abort = Completer<void>();
    try {
      return await _fetch(request, abort.future).timeout(request.timeout);
    } on TimeoutException {
      if (!abort.isCompleted) abort.complete();
      return const VgTransportTimeout();
    } catch (e) {
      return VgTransportNetworkError(e);
    }
  }

  Future<VgTransportResult> _fetch(VgRequest request, Future<void> abort) async {
    final req = http.AbortableRequest('GET', request.uri, abortTrigger: abort)
      ..headers.addAll(request.headers);
    final response = await _client.send(req);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      if (bytes.length > vgMaxBodyBytes) break;
    }
    return VgTransportResponse(response.statusCode, bytes.takeBytes());
  }
}
