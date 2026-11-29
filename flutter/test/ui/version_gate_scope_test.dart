import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:versiongate/versiongate.dart';

import '../support/fakes.dart' show respond;
import 'support/ui_rig.dart';

class _PopObserver extends NavigatorObserver {
  int pops = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pops++;
}

Future<void> mount(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  await tester.pump();
}

bool hostInert(WidgetTester tester) {
  final ignore = tester.widget<IgnorePointer>(find.byKey(const ValueKey('vg-host-pointer')));
  final exclude = tester.widget<ExcludeSemantics>(find.byKey(const ValueKey('vg-host-semantics')));
  expect(ignore.ignoring, exclude.excluding);
  return ignore.ignoring;
}

void main() {
  tearDown(VersionGate.resetForTesting);

  group('default screens', () {
    testWidgets('force update renders fixture texts and blocks the host', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      expect(find.text(hostText), findsOneWidget);
      expect(hostInert(tester), isFalse);
      rig.script('force_update.json');
      await rig.check(tester);
      expect(find.text('Update required'), findsOneWidget);
      expect(find.text('Please update to continue.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Update'), findsOneWidget);
      expect(hostInert(tester), isTrue);
      await tester.tap(find.widgetWithText(FilledButton, 'Update'));
      await tester.pump();
      expect(rig.opener.opened.single.toString(), 'https://apps.apple.com/app/id123456789');
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('maintenance renders text, end time and link', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance_with_link.json');
      await rig.check(tester);
      expect(find.text('Down for maintenance'), findsOneWidget);
      expect(find.text('We will be back shortly.'), findsOneWidget);
      final end = DateTime.utc(2026, 11, 11, 12).toLocal();
      expect(find.textContaining('${end.year}'), findsOneWidget);
      expect(hostInert(tester), isTrue);
      await tester.tap(find.widgetWithText(FilledButton, 'Status page'));
      await tester.pump();
      expect(rig.opener.opened.single.toString(), 'https://status.example.com');
    });

    testWidgets('maintenance without ends_at or link shows neither', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance.json');
      await rig.check(tester);
      expect(find.text('Down for maintenance'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('soft update dialog shows both buttons', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('soft_update.json');
      await rig.check(tester);
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('A new version is ready.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Update'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Later'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Update'));
      await tester.pump();
      expect(rig.opener.opened.single.toString(), 'https://apps.apple.com/app/id123456789');
    });

    testWidgets('ok status draws no overlay and leaves the host usable', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('ok.json');
      await rig.check(tester);
      expect(hostInert(tester), isFalse);
      expect(find.byKey(const ValueKey('vg-overlay')), findsNothing);
    });

    testWidgets('texts are plain text, markup is not interpreted', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.transport.script.add(
        respond(
          200,
          fixture('force_update.json').replaceFirst('Update required', '<b>Update</b> **now**'),
        ),
      );
      await rig.check(tester);
      expect(find.text('<b>Update</b> **now**'), findsOneWidget);
    });
  });

  group('custom builders', () {
    testWidgets('each builder replaces its default and receives decision and actions', (
      tester,
    ) async {
      final rig = UiRig();
      final seen = <String>[];
      VgActions? actions;
      Widget builder(String tag, BuildContext c, VgDecision d, VgActions a) {
        seen.add('$tag:${d.status.name}');
        actions = a;
        return Text('custom-$tag-${d.update?.title ?? d.maintenance?.title}');
      }

      await mount(
        tester,
        rig.app(
          force: (c, d, a) => builder('force', c, d, a),
          soft: (c, d, a) => builder('soft', c, d, a),
          maintenance: (c, d, a) => builder('maint', c, d, a),
        ),
      );
      rig.script('force_update.json');
      await rig.check(tester);
      expect(find.text('custom-force-Update required'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      rig.script('maintenance.json');
      await rig.check(tester);
      expect(find.text('custom-maint-Down for maintenance'), findsOneWidget);
      rig.script('soft_update.json');
      await rig.check(tester);
      expect(find.text('custom-soft-Update available'), findsOneWidget);
      expect(seen, containsAll(['force:forceUpdate', 'maint:maintenance', 'soft:softUpdate']));
      final opened = actions!.openStore();
      await tester.pump();
      expect(await opened, isTrue);
      expect(rig.opener.opened, hasLength(1));
    });
  });

  group('blocking behavior', () {
    testWidgets('back does nothing on force update and maintenance', (tester) async {
      final rig = UiRig();
      final pops = _PopObserver();
      await mount(tester, rig.app(observers: [pops]));
      rig.script('force_update.json');
      await rig.check(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      expect(find.text('Update required'), findsOneWidget);
      expect(pops.pops, 0);
      rig.script('maintenance.json');
      await rig.check(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      expect(find.text('Down for maintenance'), findsOneWidget);
    });

    testWidgets('tap outside the content does not remove a blocking screen', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.tapAt(const Offset(2, 2));
      await tester.drag(find.text('Update required'), const Offset(400, 0));
      await tester.pump();
      expect(find.text('Update required'), findsOneWidget);
    });

    testWidgets('the screen goes away when a later check returns another status', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('force_update.json');
      await rig.check(tester);
      expect(find.text('Update required'), findsOneWidget);
      rig.script('ok.json');
      await rig.check(tester);
      expect(find.text('Update required'), findsNothing);
      expect(hostInert(tester), isFalse);
      rig.script('maintenance.json');
      await rig.check(tester);
      expect(find.text('Down for maintenance'), findsOneWidget);
      rig.script('ok.json');
      await rig.check(tester);
      expect(find.text('Down for maintenance'), findsNothing);
    });

    testWidgets('a failed store launch keeps the screen and shows the URL', (tester) async {
      final rig = UiRig(openResult: false);
      await mount(tester, rig.app());
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Update'));
      await tester.pump();
      expect(find.text('Update required'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byType(SelectableText)).data,
        'https://apps.apple.com/app/id123456789',
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('soft update dismissal', () {
    testWidgets('secondary hides the dialog until the re-prompt time, also after a restart', (
      tester,
    ) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('soft_update.json');
      await rig.check(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Later'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Update available'), findsNothing);
      expect(hostInert(tester), isFalse);

      // Restart: new singleton on the same storage and clock.
      await tester.pumpWidget(const SizedBox());
      VersionGate.resetForTesting();
      final restarted = UiRig.reusing(rig);
      await mount(tester, restarted.app());
      restarted.script('soft_update.json');
      restarted.clock.now = rig.clock.now + 3600 * 1000;
      await restarted.check(tester);
      expect(find.text('Update available'), findsNothing);

      restarted.clock.now = rig.clock.now + 86400 * 1000 + 5000;
      restarted.script('soft_update.json');
      await restarted.check(tester);
      expect(find.text('Update available'), findsOneWidget);
    });

    testWidgets('back on the soft dialog acts as the secondary button', (tester) async {
      final rig = UiRig();
      final pops = _PopObserver();
      await mount(tester, rig.app(observers: [pops]));
      rig.script('soft_update.json');
      await rig.check(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      await tester.pump();
      expect(find.text('Update available'), findsNothing);
      expect(pops.pops, 0);
      expect(VersionGate.instance.decision.value.shouldPrompt, isFalse);
    });
  });

  group('triggers', () {
    testWidgets('maintenance polls every ttl_seconds only while visible', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance.json');
      await rig.check(tester);
      expect(rig.transport.requests, hasLength(1));
      for (var i = 0; i < 2; i++) {
        rig.script('maintenance.json');
        rig.clock.now += 60000;
        await tester.pump(const Duration(seconds: 60));
        await tester.pump();
        expect(rig.transport.requests, hasLength(2 + i));
      }
      await tester.pump(const Duration(seconds: 59));
      expect(rig.transport.requests, hasLength(3));

      rig.script('ok.json');
      rig.clock.now += 60000;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(rig.transport.requests, hasLength(4));
      expect(find.text('Down for maintenance'), findsNothing);
      await tester.pump(const Duration(seconds: 300));
      expect(rig.transport.requests, hasLength(4));
    });

    testWidgets('the force update screen does not poll', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pump(const Duration(seconds: 900));
      expect(rig.transport.requests, hasLength(1));
    });

    testWidgets('resume triggers exactly one check', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('ok.json');
      rig.clock.now += 1000 * 1000;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(rig.transport.requests, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(rig.transport.requests, hasLength(1));
    });
  });

  group('holdUntilFirstDecision', () {
    const hold = VgOptions(
      baseUrl: 'https://check.example.test',
      autoCheck: false,
      logLevel: VgLogLevel.none,
      holdUntilFirstDecision: true,
    );

    testWidgets('default false renders the host at once', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      expect(find.text(hostText), findsOneWidget);
    });

    testWidgets('withholds the host in the scaffold color until the first resolution', (
      tester,
    ) async {
      final rig = UiRig(options: hold);
      const bg = Color(0xFF123456);
      await mount(tester, rig.app(themeData: ThemeData(scaffoldBackgroundColor: bg)));
      expect(find.text(hostText), findsNothing);
      final box = tester.widget<ColoredBox>(find.byType(ColoredBox).first);
      expect(box.color, bg);
      expect(box.child, isNull);
      rig.script('ok.json');
      await rig.check(tester);
      expect(find.text(hostText), findsOneWidget);
    });

    testWidgets('proceeds after 2 seconds when no resolution arrived', (tester) async {
      final rig = UiRig(options: hold);
      await mount(tester, rig.app());
      await tester.pump(const Duration(milliseconds: 1900));
      expect(find.text(hostText), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(hostText), findsOneWidget);
    });

    testWidgets('a failed first check releases the host too', (tester) async {
      final rig = UiRig(options: hold);
      await mount(tester, rig.app());
      rig.transport.script
        ..add(respond(404))
        ..add(respond(404));
      await rig.check(tester);
      expect(find.text(hostText), findsOneWidget);
    });

    testWidgets('a blocking first decision shows the screen over the host', (tester) async {
      final rig = UiRig(options: hold);
      await mount(tester, rig.app());
      rig.script('force_update.json');
      await rig.check(tester);
      expect(find.text('Update required'), findsOneWidget);
      expect(hostInert(tester), isTrue);
    });
  });

  group('accessibility', () {
    testWidgets('no overflow at text scale 2.0 on a small screen', (tester) async {
      final rig = UiRig();
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(rig.app(textScale: 2));
      for (final name in ['force_update.json', 'maintenance_with_link.json', 'soft_update.json']) {
        rig.script(name);
        await rig.check(tester);
        expect(tester.takeException(), isNull, reason: name);
      }
    });

    testWidgets('right-to-left lays out without errors', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app(direction: TextDirection.rtl));
      for (final name in ['force_update.json', 'maintenance_with_link.json', 'soft_update.json']) {
        rig.script(name);
        await rig.check(tester);
        expect(tester.takeException(), isNull, reason: name);
        expect(Directionality.of(tester.element(find.byType(Material).last)), TextDirection.rtl);
      }
    });

    testWidgets('controls have labels and are at least 48 logical pixels', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance_with_link.json');
      await rig.check(tester);
      expect(find.bySemanticsLabel('Status page'), findsOneWidget);
      expect(tester.getSize(find.widgetWithText(FilledButton, 'Status page')).height, 48);
      rig.script('soft_update.json');
      await rig.check(tester);
      expect(find.bySemanticsLabel('Update'), findsOneWidget);
      expect(find.bySemanticsLabel('Later'), findsOneWidget);
      for (final label in ['Update', 'Later']) {
        final size = tester.getSize(find.bySemanticsLabel(label));
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
      }
      rig.script('force_update.json');
      await rig.check(tester);
      final node = tester.getSemantics(find.bySemanticsLabel('Update'));
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.label, 'Update');
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('the host is hidden from semantics while a blocking screen shows', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = UiRig();
      await mount(tester, rig.app());
      expect(find.semantics.byLabel(hostText), findsOneWidget);
      rig.script('force_update.json');
      await rig.check(tester);
      expect(find.semantics.byLabel(hostText), findsNothing);
      expect(find.semantics.byLabel('Update'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('works under a CupertinoApp', (tester) async {
    final rig = UiRig();
    await mount(tester, rig.cupertinoApp());
    for (final name in ['force_update.json', 'maintenance_with_link.json', 'soft_update.json']) {
      rig.script(name);
      await rig.check(tester);
      expect(tester.takeException(), isNull, reason: name);
    }
    expect(find.text('Update available'), findsOneWidget);
  });
}
