// ignore_for_file: public_member_api_docs
import 'dart:convert';

import 'models.dart';
import 'response.dart';

String storageKeyFor(String appKey) => 'versionfloor.v1.$appKey';

/// The persisted blob: request key, last response, fetch time and dismissals.
class VfCacheRecord {
  VfCacheRecord({
    required this.key,
    required this.response,
    required this.fetchedAt,
    Map<String, int>? dismissals,
  }) : dismissals = dismissals ?? {};

  final VfRequestKey key;

  /// Null after a failed check cleared the response but kept the dismissals.
  final VfResponse? response;
  final int fetchedAt;
  final Map<String, int> dismissals;

  String encode() => jsonEncode({
    'v': 1,
    'key': key.toJson(),
    'fetched_at': fetchedAt,
    'response': response?.toJson(),
    'dismissals': dismissals,
  });

  /// A corrupt or unreadable blob counts as no record.
  static VfCacheRecord? tryDecode(String? blob) {
    if (blob == null) return null;
    try {
      final doc = jsonDecode(blob);
      if (doc is! Map<String, Object?> || doc['v'] != 1) return null;
      final key = VfRequestKey.tryFromJson(doc['key']);
      final fetchedAt = doc['fetched_at'];
      if (key == null || fetchedAt is! int) return null;
      final rawResponse = doc['response'];
      final response = rawResponse == null ? null : VfResponse.tryFromJson(rawResponse);
      if (rawResponse != null && response == null) return null;
      final rawDismissals = doc['dismissals'];
      if (rawDismissals is! Map<String, Object?>) return null;
      final dismissals = <String, int>{};
      for (final entry in rawDismissals.entries) {
        final at = entry.value;
        if (at is! int) return null;
        dismissals[entry.key] = at;
      }
      return VfCacheRecord(
        key: key,
        response: response,
        fetchedAt: fetchedAt,
        dismissals: dismissals,
      );
    } catch (_) {
      return null;
    }
  }
}
