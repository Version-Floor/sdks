// ignore_for_file: public_member_api_docs
import 'interfaces.dart';
import 'models.dart';
import 'response.dart';
import 'version.dart';

const _retryDelay = Duration(milliseconds: 500);
const _maxOsVersionLength = 32;

/// Outcome of one fetch: a valid response, or the error that ended it.
class VfFetchOutcome {
  const VfFetchOutcome.success(VfResponse this.response) : error = null;
  const VfFetchOutcome.failure(Object this.error) : response = null;

  final VfResponse? response;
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
class VfDecisionClient {
  VfDecisionClient({
    required this.transport,
    required this.clock,
    required this.baseUrl,
    required this.timeout,
  });

  final VfTransport transport;
  final VfClock clock;
  final String baseUrl;
  final Duration timeout;

  Uri buildUri(VfRequestKey key, {String? locale, String? osVersion}) {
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

  Future<VfFetchOutcome> fetch(VfRequestKey key, {String? locale, String? osVersion}) async {
    final VfRequest request;
    try {
      request = VfRequest(
        uri: buildUri(key, locale: locale, osVersion: osVersion),
        headers: const {'X-VersionFloor-SDK': 'flutter/$vfSdkVersion'},
        timeout: timeout,
      );
    } catch (e) {
      return VfFetchOutcome.failure(VfException('Invalid base URL or request', e));
    }

    Object error = const VfException('No attempt was made');
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt == 1) await clock.delay(_retryDelay);
      VfTransportResult result;
      try {
        result = await transport.get(request);
      } catch (e) {
        result = VfTransportNetworkError(e);
      }
      switch (result) {
        case VfTransportResponse(:final status, :final body):
          if (status == 200) {
            final parsed = VfResponse.tryParseBody(body);
            if (parsed != null) return VfFetchOutcome.success(parsed);
            return const VfFetchOutcome.failure(VfException('Invalid decision response'));
          }
          error = VfException('HTTP $status');
          if (status < 500) return VfFetchOutcome.failure(error);
        case VfTransportTimeout():
          error = const VfException('Request timed out');
        case VfTransportNetworkError(:final cause):
          error = VfException('Network error', cause);
      }
    }
    return VfFetchOutcome.failure(error);
  }

  // encodeQueryComponent writes spaces as '+'; %20 is unambiguous.
  static String _encode(String value) => Uri.encodeComponent(value);
}
