// ignore_for_file: public_member_api_docs
import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../interfaces.dart';
import '../version.dart';

/// `VfTransport` over `package:http`. Reads at most one byte past the size cap.
class HttpVfTransport implements VfTransport {
  HttpVfTransport([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<VfTransportResult> get(VfRequest request) async {
    final abort = Completer<void>();
    try {
      return await _fetch(request, abort.future).timeout(request.timeout);
    } on TimeoutException {
      if (!abort.isCompleted) abort.complete();
      return const VfTransportTimeout();
    } catch (e) {
      return VfTransportNetworkError(e);
    }
  }

  Future<VfTransportResult> _fetch(VfRequest request, Future<void> abort) async {
    final req = http.AbortableRequest('GET', request.uri, abortTrigger: abort)
      ..headers.addAll(request.headers);
    final response = await _client.send(req);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      if (bytes.length > vfMaxBodyBytes) break;
    }
    return VfTransportResponse(response.statusCode, bytes.takeBytes());
  }
}
