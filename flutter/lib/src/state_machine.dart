import 'package:flutter/foundation.dart';

import 'cache_record.dart';
import 'decision_client.dart';
import 'interfaces.dart';
import 'models.dart';

/// The client state machine of 06 section 4, behind injectable clock, transport and storage.
class VgStateMachine {
  VgStateMachine({
    required this.appKey,
    required this.clock,
    required this.storage,
    required this.client,
    required this.reporter,
    this.enabled = true,
    this.requestKey,
    this.locale,
    this.osVersion,
  });

  final String appKey;
  final VgClock clock;
  final VgStorage storage;
  final VgDecisionClient client;
  final VgReporter reporter;
  final bool enabled;

  /// Null means no IO: unsupported platform or detection failed.
  VgRequestKey? requestKey;
  String? locale;
  String? osVersion;

  final ValueNotifier<VgDecision> decision = ValueNotifier(VgDecision.fallback);

  /// `cache.ttl_seconds` of the last response behind [decision]; null before one exists.
  int? ttlSeconds;

  Future<VgDecision>? _inFlight;
  Future<void> _tail = Future.value();
  int _generation = 0;

  String get _storageKey => storageKeyFor(appKey);

  /// Concurrent calls share one request. Never throws.
  Future<VgDecision> check({bool force = false}) {
    final running = _inFlight;
    if (running != null) return running;
    late final Future<VgDecision> run;
    run = _run(force).whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
    });
    _inFlight = run;
    return run;
  }

  /// Records a dismissal for the current soft update; changes nothing otherwise.
  Future<VgDecision> dismissSoft() async {
    try {
      return await _locked(() async {
        final current = decision.value;
        final key = requestKey;
        if (current.status != VgStatus.softUpdate || key == null) return current;
        final rec = await _load(key);
        final response = rec?.response;
        if (rec == null || response == null || response.status != VgStatus.softUpdate) {
          return current;
        }
        final now = clock.nowMs();
        rec.dismissals[response.promptKey] = now;
        await _save(rec);
        return _emit(_decide(rec, current.source, now), _generation);
      });
    } catch (e, s) {
      reporter.report(e, s);
      return decision.value;
    }
  }

  /// Deletes the record and its dismissals; starts no request.
  Future<void> reset() async {
    _generation++;
    _inFlight = null;
    decision.value = VgDecision.fallback;
    try {
      await _locked(() => storage.remove(_storageKey));
    } catch (e, s) {
      reporter.report(e, s);
    }
  }

  Future<VgDecision> _run(bool force) async {
    final gen = _generation;
    try {
      final key = requestKey;
      if (!enabled || key == null) return _emit(VgDecision.fallback, gen);

      final rec = await _locked(() => _load(key, clearMismatch: true));
      final now = clock.nowMs();
      final response = rec?.response;
      if (rec != null &&
          response != null &&
          !force &&
          now >= rec.fetchedAt &&
          now - rec.fetchedAt < response.ttlSeconds * 1000) {
        return _emit(_decide(rec, VgSource.cache, now), gen);
      }

      final outcome = await client.fetch(key, locale: locale, osVersion: osVersion);
      final fresh = outcome.response;
      if (fresh != null) {
        return await _locked(() async {
          if (gen != _generation) return decision.value;
          final latest = await _load(key);
          final next = VgCacheRecord(
            key: key,
            response: fresh,
            fetchedAt: now,
            dismissals: latest?.dismissals,
          );
          await _save(next);
          return _emit(_decide(next, VgSource.network, now), gen);
        });
      }

      reporter.report(outcome.error ?? const VgException('Check failed'));
      return await _locked(() async {
        if (gen != _generation) return decision.value;
        final latest = await _load(key);
        final cached = latest?.response;
        final rolledBack = latest != null && now < latest.fetchedAt;
        if (latest != null &&
            cached != null &&
            !rolledBack &&
            (cached.status == VgStatus.forceUpdate || cached.status == VgStatus.maintenance) &&
            now - latest.fetchedAt < (cached.ttlSeconds + cached.staleIfErrorSeconds) * 1000) {
          return _emit(_decide(latest, VgSource.staleCache, now), gen);
        }
        final blocking =
            cached?.status == VgStatus.forceUpdate || cached?.status == VgStatus.maintenance;
        if (blocking) await _clearResponse(latest);
        return _emit(VgDecision.fallback, gen);
      });
    } catch (e, s) {
      reporter.report(e, s);
      return gen == _generation ? _emit(VgDecision.fallback, gen) : decision.value;
    }
  }

  VgDecision _emit(VgDecision value, int gen) {
    if (gen != _generation) return decision.value;
    decision.value = value;
    return value;
  }

  VgDecision _decide(VgCacheRecord rec, VgSource source, int now) {
    final r = rec.response!;
    ttlSeconds = r.ttlSeconds;
    var shouldPrompt = r.status != VgStatus.ok;
    if (r.status == VgStatus.softUpdate) {
      final at = rec.dismissals[r.promptKey];
      final repromptMs = (r.update?.repromptAfterSeconds ?? 0) * 1000;
      shouldPrompt = at == null || now - at >= repromptMs;
    }
    return VgDecision(
      status: r.status,
      source: source,
      shouldPrompt: shouldPrompt,
      update: r.update,
      maintenance: r.maintenance,
      revision: r.revision,
      ruleId: r.ruleId,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(rec.fetchedAt, isUtc: true),
    );
  }

  /// Reads the record for [key]. A record of another key is dropped, and cleared when asked.
  Future<VgCacheRecord?> _load(VgRequestKey key, {bool clearMismatch = false}) async {
    try {
      final rec = VgCacheRecord.tryDecode(await storage.read(_storageKey));
      if (rec == null) return null;
      if (rec.key != key) {
        if (clearMismatch) await storage.remove(_storageKey);
        return null;
      }
      return rec;
    } catch (e, s) {
      reporter.report(e, s);
      return null;
    }
  }

  Future<void> _save(VgCacheRecord rec) async {
    try {
      await storage.write(_storageKey, rec.encode());
    } catch (e, s) {
      reporter.report(e, s);
    }
  }

  /// Drops the cached response and keeps the dismissals.
  Future<void> _clearResponse(VgCacheRecord? rec) async {
    try {
      if (rec == null || rec.dismissals.isEmpty) {
        if (rec != null) await storage.remove(_storageKey);
        return;
      }
      await storage.write(
        _storageKey,
        VgCacheRecord(
          key: rec.key,
          response: null,
          fetchedAt: 0,
          dismissals: rec.dismissals,
        ).encode(),
      );
    } catch (e, s) {
      reporter.report(e, s);
    }
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action());
    _tail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}
