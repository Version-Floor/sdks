import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/versionfloor.dart';

import '../../support/fakes.dart';

const appKey = 'vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2';
const hostText = 'Host home page';

String fixture(String name) =>
    File('${contractDir.path}/fixtures/responses/$name').readAsStringSync();

/// A configured SDK on fakes plus a helper that mounts the scope in a MaterialApp.
class UiRig {
  UiRig({VfOptions? options, this.openResult = true})
    : clock = VirtualClock(),
      storage = MemoryStorage() {
    this.options =
        options ??
        const VfOptions(
          baseUrl: 'https://check.example.test',
          autoCheck: false,
          logLevel: VfLogLevel.none,
        );
    opener = RigOpener(this);
    clock.now = 1000;
    VersionFloor.configureForTesting(
      appKey,
      options: this.options,
      dependencies: VfDependencies(
        clock: clock,
        transport: transport,
        storage: storage,
        urlOpener: opener,
        environment: FixedEnvironment(),
      ),
    );
  }

  /// A fresh SDK instance on the storage and clock of [previous], as after an app restart.
  UiRig.reusing(UiRig previous) : this._(previous);

  UiRig._(UiRig previous) : clock = previous.clock, storage = previous.storage, openResult = true {
    options = previous.options;
    opener = RigOpener(this);
    VersionFloor.configureForTesting(
      appKey,
      options: options,
      dependencies: VfDependencies(
        clock: clock,
        transport: transport,
        storage: storage,
        urlOpener: opener,
        environment: FixedEnvironment(),
      ),
    );
  }

  final VirtualClock clock;
  final MemoryStorage storage;
  final transport = ScriptedTransport();
  late final VfOptions options;
  late final RigOpener opener;
  bool openResult;

  void script(String name) => transport.script.add(respond(200, fixture(name)));

  /// Runs a check on the fake clock without advancing time, then rebuilds.
  Future<VfDecision> check(WidgetTester tester, {bool force = true}) async {
    var done = false;
    final future = VersionFloor.instance.check(force: force)..whenComplete(() => done = true);
    for (var i = 0; i < 20 && !done; i++) {
      await tester.pump();
    }
    await tester.pump();
    await tester.pump();
    return future;
  }

  Widget app({
    VfTheme? theme,
    VfScreenBuilder? force,
    VfScreenBuilder? soft,
    VfScreenBuilder? maintenance,
    TextDirection? direction,
    double? textScale,
    ThemeData? themeData,
    List<NavigatorObserver> observers = const [],
  }) {
    return MaterialApp(
      theme: themeData,
      navigatorObservers: observers,
      home: Scaffold(
        key: const ValueKey('host'),
        body: Center(
          child: TextButton(onPressed: () {}, child: const Text(hostText)),
        ),
      ),
      builder: (context, child) {
        Widget out = VersionFloorScope(
          theme: theme,
          forceUpdateBuilder: force,
          softUpdateBuilder: soft,
          maintenanceBuilder: maintenance,
          child: child,
        );
        if (textScale != null) {
          out = MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: out,
          );
        }
        if (direction != null) out = Directionality(textDirection: direction, child: out);
        return out;
      },
    );
  }

  Widget cupertinoApp() => CupertinoApp(
    home: const CupertinoPageScaffold(child: Center(child: Text(hostText))),
    builder: (context, child) => VersionFloorScope(child: child),
  );
}

class RigOpener implements VfUrlOpener {
  RigOpener(this.rig);

  final UiRig rig;
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return rig.openResult;
  }
}
