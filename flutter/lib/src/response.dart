// ignore_for_file: public_member_api_docs
import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';
import 'version.dart';

const _allowedSchemes = {'https', 'itms-apps', 'market'};
const _maxSeconds = 3153600000; // 100 years, keeps millisecond math far from overflow

final _schemePattern = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*):');

/// True when the string starts with an allowed scheme (the 06 section 4 rule).
bool hasAllowedScheme(Object? url) {
  if (url is! String) return false;
  final match = _schemePattern.firstMatch(url);
  return match != null && _allowedSchemes.contains(match.group(1)!.toLowerCase());
}

/// Gate for every URL the SDK opens.
Uri? allowedUri(String url) {
  if (!hasAllowedScheme(url)) return null;
  final uri = Uri.tryParse(url);
  if (uri == null || !_allowedSchemes.contains(uri.scheme.toLowerCase())) return null;
  return uri;
}

/// A validated decision response, in the shape the cache stores.
class VfResponse {
  const VfResponse({
    required this.status,
    required this.ttlSeconds,
    required this.staleIfErrorSeconds,
    this.revision,
    this.ruleId,
    this.promptKey = '',
    this.update,
    this.maintenance,
  });

  final VfStatus status;
  final int ttlSeconds;
  final int staleIfErrorSeconds;
  final int? revision;
  final String? ruleId;
  final String promptKey;
  final VfUpdate? update;
  final VfMaintenance? maintenance;

  Map<String, Object?> toJson() => {
    'status': _wireStatus(status),
    'revision': revision,
    'rule_id': ruleId,
    'prompt_key': promptKey,
    'update': update == null
        ? null
        : {
            'store_url': update!.storeUrl,
            'title': update!.title,
            'message': update!.message,
            'latest_version': update!.latestVersion,
            'primary_label': update!.primaryLabel,
            'secondary_label': update!.secondaryLabel,
            'reprompt_after_seconds': update!.repromptAfterSeconds,
          },
    'maintenance': maintenance == null
        ? null
        : {
            'title': maintenance!.title,
            'message': maintenance!.message,
            'ends_at': maintenance!.endsAt?.toUtc().toIso8601String(),
            'link': maintenance!.link == null
                ? null
                : {'label': maintenance!.link!.label, 'url': maintenance!.link!.url},
          },
    'cache': {'ttl_seconds': ttlSeconds, 'stale_if_error_seconds': staleIfErrorSeconds},
  };

  /// Validates a decoded document; null means the response is invalid.
  static VfResponse? tryFromJson(Object? doc) {
    if (doc is! Map<String, Object?>) return null;
    final status = doc['status'];
    if (status is! String) return null;
    final cache = doc['cache'];
    if (cache is! Map<String, Object?>) return null;
    final ttl = _seconds(cache['ttl_seconds']);
    final stale = _seconds(cache['stale_if_error_seconds']);
    if (ttl == null || stale == null) return null;
    final revision = _int(doc['revision']);
    final ruleId = _string(doc['rule_id']);
    final promptKey = _string(doc['prompt_key']) ?? '';

    switch (status) {
      case 'soft_update' || 'force_update':
        final u = doc['update'];
        if (u is! Map<String, Object?>) return null;
        final title = u['title'];
        final message = u['message'];
        final storeUrl = u['store_url'];
        if (title is! String || message is! String || !hasAllowedScheme(storeUrl)) {
          return null;
        }
        return VfResponse(
          status: status == 'soft_update' ? VfStatus.softUpdate : VfStatus.forceUpdate,
          ttlSeconds: ttl,
          staleIfErrorSeconds: stale,
          revision: revision,
          ruleId: ruleId,
          promptKey: promptKey,
          update: VfUpdate(
            storeUrl: storeUrl as String,
            title: title,
            message: message,
            latestVersion: _string(u['latest_version']),
            primaryLabel: _string(u['primary_label']),
            secondaryLabel: _string(u['secondary_label']),
            repromptAfterSeconds: _seconds(u['reprompt_after_seconds']),
          ),
        );
      case 'maintenance':
        final m = doc['maintenance'];
        if (m is! Map<String, Object?>) return null;
        final title = m['title'];
        final message = m['message'];
        if (title is! String || message is! String) return null;
        return VfResponse(
          status: VfStatus.maintenance,
          ttlSeconds: ttl,
          staleIfErrorSeconds: stale,
          revision: revision,
          ruleId: ruleId,
          promptKey: promptKey,
          maintenance: VfMaintenance(
            title: title,
            message: message,
            endsAt: _date(m['ends_at']),
            link: _link(m['link']),
          ),
        );
      default:
        return VfResponse(
          status: VfStatus.ok,
          ttlSeconds: ttl,
          staleIfErrorSeconds: stale,
          revision: revision,
          ruleId: ruleId,
        );
    }
  }

  /// Body rules of the contract kit: 1 to 65,536 bytes of UTF-8 JSON.
  static VfResponse? tryParseBody(Uint8List body) {
    if (body.isEmpty || body.length > vfMaxBodyBytes) return null;
    try {
      return tryFromJson(jsonDecode(utf8.decode(body)));
    } on FormatException {
      return null;
    }
  }
}

String _wireStatus(VfStatus status) => switch (status) {
  VfStatus.ok => 'ok',
  VfStatus.softUpdate => 'soft_update',
  VfStatus.forceUpdate => 'force_update',
  VfStatus.maintenance => 'maintenance',
};

String? _string(Object? v) => v is String ? v : null;

int? _int(Object? v) => v is num && v.isFinite && v == v.truncate() ? v.toInt() : null;

int? _seconds(Object? v) {
  final n = _int(v);
  if (n == null || n < 0) return null;
  return n > _maxSeconds ? _maxSeconds : n;
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

VfMaintenanceLink? _link(Object? v) {
  if (v is! Map<String, Object?>) return null;
  final label = v['label'];
  final url = v['url'];
  if (label is! String || !hasAllowedScheme(url)) return null;
  return VfMaintenanceLink(label: label, url: url! as String);
}
