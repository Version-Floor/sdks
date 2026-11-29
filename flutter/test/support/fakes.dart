import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:versiongate/src/interfaces.dart';

/// Directory of the shared contract kit, relative to the package root.
final Directory contractDir = Directory('../contract');

class VirtualClock implements VgClock {
  int now = 0;
  final List<Duration> delays = [];

  @override
  int nowMs() => now;

  @override
  Future<void> delay(Duration duration) async => delays.add(duration);
}

class MemoryStorage implements VgStorage {
  final Map<String, String> data = {};
  final List<String> calls = [];
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async {
    calls.add('read');
    if (failReads) throw StateError('read failed');
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    calls.add('write');
    if (failWrites) throw StateError('write failed');
    data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    calls.add('remove');
    if (failWrites) throw StateError('remove failed');
    data.remove(key);
  }
}

/// Serves scripted results in order; an unscripted call fails the test.
class ScriptedTransport implements VgTransport {
  final List<VgTransportResult> script = [];
  final List<VgRequest> requests = [];
  Completer<void>? gate;

  @override
  Future<VgTransportResult> get(VgRequest request) async {
    requests.add(request);
    await gate?.future;
    if (script.isEmpty) throw StateError('Transport call without a scripted outcome');
    return script.removeAt(0);
  }
}

VgTransportResponse respond(int status, [String body = '']) =>
    VgTransportResponse(status, Uint8List.fromList(body.codeUnits));

class FixedEnvironment implements VgEnvironment {
  FixedEnvironment({
    this.platform = 'ios',
    this.locale = 'tr-TR',
    this.osVersion = '17.4',
    this.version = '2.0.1',
    this.build = '57',
  });

  @override
  String? platform;
  @override
  String? locale;
  @override
  String? osVersion;
  String version;
  String build;
  int packageInfoCalls = 0;

  @override
  Future<({String version, String build})> packageInfo() async {
    packageInfoCalls++;
    return (version: version, build: build);
  }
}

class RecordingOpener implements VgUrlOpener {
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return true;
  }
}
