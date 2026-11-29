import 'interfaces.dart';
import 'models.dart';
import 'response.dart';
import 'version.dart';

const _retryDelay = Duration(milliseconds: 500);
const _maxOsVersionLength = 32;

/// Outcome of one fetch: a valid response, or the error that ended it.
class VgFetchOutcome {
  const VgFetchOutcome.success(VgResponse this.response) : error = null;
  const VgFetchOutcome.failure(Object this.error) : response = null;

  final VgResponse? response;
  final Object? error;
}

/// Trims, cuts to 32 characters and omits an empty value (06 section 4).
String? normalizeOsVersion(String? raw) {
  var value = (raw ?? '').trim();
  if (value.length > _maxOsVersionLength) {
    value = value.substring(0, _maxOsVersionLength);
    final last = value.codeUnitAt(value.length - 1);
    if (last >= 0xD800 && last <= 0xDBFF) value = value.substring(0, value.length - 1);
  }
  return value.isEmpty ? null : value;
}

/// One GET with one retry; no caching and no policy.
class VgDecisionClient {
  VgDecisionClient({
    required this.transport,
    required this.clock,
    required this.baseUrl,
    required this.timeout,
  });

  final VgTransport transport;
  final VgClock clock;
  final String baseUrl;
  final Duration timeout;

  Uri buildUri(VgRequestKey key, {String? locale, String? osVersion}) {
    final query = <String, String>{
      'platform': key.platform,
      'version': key.version,
      if (key.build != null && key.build!.isNotEmpty) 'build': key.build!,
      if (locale != null && locale.isNotEmpty) 'locale': locale,
      'os_version': ?normalizeOsVersion(osVersion),
    };
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final qs = query.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${_encode(e.value)}')
        .join('&');
    return Uri.parse('$base/v1/apps/${Uri.encodeComponent(key.appKey)}/decision?$qs');
  }

  Future<VgFetchOutcome> fetch(VgRequestKey key, {String? locale, String? osVersion}) async {
    final VgRequest request;
    try {
      request = VgRequest(
        uri: buildUri(key, locale: locale, osVersion: osVersion),
        headers: const {'X-VersionGate-SDK': 'flutter/$vgSdkVersion'},
        timeout: timeout,
      );
    } catch (e) {
      return VgFetchOutcome.failure(VgException('Invalid base URL or request', e));
    }

    Object error = const VgException('No attempt was made');
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt == 1) await clock.delay(_retryDelay);
      VgTransportResult result;
      try {
        result = await transport.get(request);
      } catch (e) {
        result = VgTransportNetworkError(e);
      }
      switch (result) {
        case VgTransportResponse(:final status, :final body):
          if (status == 200) {
            final parsed = VgResponse.tryParseBody(body);
            if (parsed != null) return VgFetchOutcome.success(parsed);
            return const VgFetchOutcome.failure(VgException('Invalid decision response'));
          }
          error = VgException('HTTP $status');
          if (status < 500) return VgFetchOutcome.failure(error);
        case VgTransportTimeout():
          error = const VgException('Request timed out');
        case VgTransportNetworkError(:final cause):
          error = VgException('Network error', cause);
      }
    }
    return VgFetchOutcome.failure(error);
  }

  // encodeQueryComponent writes spaces as '+'; %20 is unambiguous.
  static String _encode(String value) => Uri.encodeComponent(value);
}
