// ignore_for_file: public_member_api_docs
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../interfaces.dart';

class SystemClock implements VfClock {
  const SystemClock();

  @override
  int nowMs() => DateTime.now().millisecondsSinceEpoch;

  @override
  Future<void> delay(Duration duration) => Future<void>.delayed(duration);
}

/// Detection through `package_info_plus`, `dart:ui` and `dart:io`; no other plugin.
class PlatformEnvironment implements VfEnvironment {
  PlatformEnvironment({String Function()? osVersionReader})
    : _osVersionReader = osVersionReader ?? _readOsVersion;

  final String Function() _osVersionReader;

  static String _readOsVersion() => Platform.operatingSystemVersion;

  @override
  String? get platform => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'ios',
    TargetPlatform.android => 'android',
    _ => null,
  };

  @override
  String? get locale => PlatformDispatcher.instance.locale.toLanguageTag();

  @override
  String? get osVersion {
    try {
      return _osVersionReader();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({String version, String build})> packageInfo() async {
    final info = await PackageInfo.fromPlatform();
    return (version: info.version, build: info.buildNumber);
  }
}
