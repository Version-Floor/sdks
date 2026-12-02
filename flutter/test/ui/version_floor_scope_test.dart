import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoApp, CupertinoPageScaffold;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/versionfloor.dart';

import '../support/fakes.dart' show respond;
import 'support/ui_rig.dart';

class _Parser extends RouteInformationParser<Object> {
  @override
  Future<Object> parseRouteInformation(RouteInformation routeInformation) async => Object();
}

class _Delegate extends RouterDelegate<Object>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Object> {
  @override
  final GlobalKey<NavigatorState>? navigatorKey = GlobalKey<NavigatorState>();

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: const [MaterialPage<void>(child: Scaffold(body: Text(hostText)))],
    onDidRemovePage: (_) {},
  );
}

class _StackObserver extends NavigatorObserver {
  final List<Route<dynamic>> routes = [];

  List<String?> get names => [for (final r in routes) r.settings.name];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = routes.indexOf(oldRoute!);
    routes.remove(oldRoute);
    if (newRoute != null) routes.insert(i < 0 ? routes.length : i, newRoute);
  }
}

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
  final ignore = tester.widget<IgnorePointer>(find.byKey(const ValueKey('vf-host-pointer')));
  final exclude = tester.widget<ExcludeSemantics>(find.byKey(const ValueKey('vf-host-semantics')));
  expect(ignore.ignoring, exclude.excluding);
  return ignore.ignoring;
}

void main() {
  tearDown(VersionFloor.resetForTesting);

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

    testWidgets('a word wider than the line shrinks instead of breaking mid-word', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      rig.script('maintenance_with_link.json');
      await rig.check(tester);
      final title = tester.renderObject<RenderParagraph>(find.text('Down for maintenance'));
      const word = 'maintenance';
      final start = 'Down for maintenance'.indexOf(word);
      final boxes = title.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + word.length),
      );
      expect(boxes.map((b) => b.top).toSet(), hasLength(1));
      expect(tester.takeException(), isNull);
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
      expect(find.byKey(const ValueKey('vf-overlay')), findsNothing);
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
      VfActions? actions;
      Widget builder(String tag, BuildContext c, VfDecision d, VfActions a) {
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

    testWidgets('a tap on the scrim does nothing on force update and maintenance', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      for (final entry in {
        'force_update.json': 'Update required',
        'maintenance_with_link.json': 'Down for maintenance',
      }.entries) {
        rig.script(entry.key);
        await rig.check(tester);
        final card = tester.getRect(find.byKey(const ValueKey('vf-card')));
        final size = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(card.size.width, lessThan(size.width), reason: entry.key);
        expect(find.text(hostText), findsOneWidget, reason: 'host stays visible');
        for (final at in [const Offset(2, 2), Offset(card.center.dx, card.bottom + 8)]) {
          await tester.tapAt(at);
          await tester.pump();
        }
        expect(find.text(entry.value), findsOneWidget, reason: entry.key);
        expect(rig.opener.opened, isEmpty, reason: entry.key);
      }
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

  group('open failure feedback', () {
    testWidgets('a failed store launch on the soft dialog shows the URL', (tester) async {
      final rig = UiRig(openResult: false);
      await mount(tester, rig.app());
      rig.script('soft_update.json');
      await rig.check(tester);
      expect(find.byType(SelectableText), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Update'));
      await tester.pump();
      expect(find.text('Update available'), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byType(SelectableText)).data,
        'https://apps.apple.com/app/id123456789',
      );
    });

    testWidgets('a failed maintenance link launch shows the URL', (tester) async {
      final rig = UiRig(openResult: false);
      await mount(tester, rig.app());
      rig.script('maintenance_with_link.json');
      await rig.check(tester);
      expect(find.byType(SelectableText), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Status page'));
      await tester.pump();
      expect(find.text('Down for maintenance'), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byType(SelectableText)).data,
        'https://status.example.com',
      );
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
      VersionFloor.resetForTesting();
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
      expect(VersionFloor.instance.decision.value.shouldPrompt, isFalse);
    });
  });

  group('back with a pushed host route', () {
    const detail = 'Host detail';

    Future<void> pushDetail(WidgetTester tester, NavigatorState navigator) async {
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text(detail))),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> gesture(WidgetTester tester, String method, [Map<String, dynamic>? args]) async {
      final data = const StandardMethodCodec().encodeMethodCall(MethodCall(method, args));
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        data,
        (_) {},
      );
      await tester.pump();
    }

    Future<void> predictiveBack(WidgetTester tester) async {
      const start = {
        'touchOffset': [5.0, 300.0],
        'progress': 0.0,
        'swipeEdge': 0,
      };
      await gesture(tester, 'startBackGesture', start);
      await gesture(tester, 'updateBackGestureProgress', {
        'x': 100.0,
        'y': 300.0,
        'progress': 0.4,
        'swipeEdge': 0,
      });
      await gesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
    }

    final android = ThemeData(
      platform: TargetPlatform.android,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()},
      ),
    );

    for (final entry in {
      'force update': 'force_update.json',
      'maintenance': 'maintenance.json',
    }.entries) {
      testWidgets('back and predictive back keep the host route on ${entry.key}', (tester) async {
        final rig = UiRig();
        await mount(tester, rig.app(themeData: android));
        await pushDetail(tester, tester.state<NavigatorState>(find.byType(Navigator)));
        rig.script(entry.value);
        await rig.check(tester);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('vf-overlay')), findsOneWidget);

        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(find.text(detail), findsOneWidget);
        expect(find.byKey(const ValueKey('vf-overlay')), findsOneWidget);

        await predictiveBack(tester);
        expect(find.text(detail), findsOneWidget);
        expect(find.byKey(const ValueKey('vf-overlay')), findsOneWidget);
      });
    }

    testWidgets('back and predictive back act as secondary on the soft dialog', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app(themeData: android));
      await pushDetail(tester, tester.state<NavigatorState>(find.byType(Navigator)));
      rig.script('soft_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      expect(find.text(detail), findsOneWidget);
      expect(VersionFloor.instance.decision.value.shouldPrompt, isFalse);

      await tester.pump();
      await predictiveBack(tester);
      expect(find.text(detail), findsNothing);
    });

    testWidgets('predictive back dismisses the soft dialog and keeps the host route', (
      tester,
    ) async {
      final rig = UiRig();
      await mount(tester, rig.app(themeData: android));
      await pushDetail(tester, tester.state<NavigatorState>(find.byType(Navigator)));
      rig.script('soft_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      await predictiveBack(tester);
      expect(find.text('Update available'), findsNothing);
      expect(find.text(detail), findsOneWidget);
    });

    testWidgets('the guard route is gone once the screen leaves', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      rig.script('ok.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('vf-overlay')), findsNothing);
      expect(navigator.canPop(), isFalse);
    });

    testWidgets('pushReplacement from host code while the dialog shows replaces the host route', (
      tester,
    ) async {
      final rig = UiRig();
      final stack = _StackObserver();
      await mount(tester, rig.app(observers: [stack]));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await pushDetail(tester, navigator);
      rig.script('soft_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      unawaited(
        navigator.pushReplacement<void, void>(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: 'B'),
            builder: (_) => const Scaffold(body: Text('B')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      expect(stack.names, ['/', 'B']);
    });

    testWidgets('Navigator.pop from host code pops the host route while a screen shows', (
      tester,
    ) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await pushDetail(tester, navigator);
      rig.script('maintenance.json');
      await rig.check(tester);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text(detail), findsNothing);
      expect(find.text('Down for maintenance'), findsOneWidget);
    });

    testWidgets('back dismisses the dialog after a host route is pushed over it', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      rig.script('soft_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      await pushDetail(tester, navigator);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      expect(find.text(detail), findsOneWidget);
    });

    testWidgets('a blocking screen removes focus from the host', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      final node = FocusNode();
      addTearDown(node.dispose);
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(body: TextField(focusNode: node, autofocus: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(node.hasPrimaryFocus, isTrue);
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      expect(node.hasPrimaryFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('a soft update dialog takes keyboard focus from the host', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: TextField(autofocus: true))),
        ),
      );
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus;
      expect(focused, isNotNull);
      rig.script('soft_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      expect(focused!.hasPrimaryFocus, isFalse);
    });

    testWidgets('back stays blocked with a nested Navigator inside the host route', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push<void>(
              MaterialPageRoute<void>(
                builder: (_) => Navigator(
                  onGenerateRoute: (_) =>
                      MaterialPageRoute<void>(builder: (_) => const Text('nested')),
                ),
              ),
            ),
      );
      await tester.pumpAndSettle();
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('nested'), findsOneWidget);
    });

    for (final entry in {
      'force update': 'force_update.json',
      'maintenance': 'maintenance.json',
      'soft update': 'soft_update.json',
    }.entries) {
      testWidgets('NavigatorPopHandler with an inner Navigator: back on ${entry.key}', (
        tester,
      ) async {
        final rig = UiRig();
        await mount(tester, rig.app());
        final inner = GlobalKey<NavigatorState>();
        unawaited(
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => NavigatorPopHandler<void>(
                    onPopWithResult: (_) => inner.currentState!.maybePop(),
                    child: Navigator(
                      key: inner,
                      onGenerateRoute: (settings) => MaterialPageRoute<void>(
                        builder: (_) => Text(settings.name == '/' ? 'inner root' : 'inner next'),
                      ),
                    ),
                  ),
                ),
              ),
        );
        await tester.pumpAndSettle();
        unawaited(inner.currentState!.pushNamed('/next'));
        await tester.pumpAndSettle();
        rig.script(entry.value);
        await rig.check(tester);
        await tester.pumpAndSettle();
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(find.text('inner next'), findsOneWidget);
        if (entry.key == 'soft update') {
          expect(find.text('Update available'), findsNothing);
          expect(VersionFloor.instance.decision.value.shouldPrompt, isFalse);
        }
      });
    }

    testWidgets('two tabs with inner navigators: back pops no inner route', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      final keys = [GlobalKey<NavigatorState>(), GlobalKey<NavigatorState>()];
      Widget tab(int i) => NavigatorPopHandler<void>(
        onPopWithResult: (_) => keys[i].currentState!.maybePop(),
        child: Navigator(
          key: keys[i],
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => Text('tab$i ${settings.name == '/' ? 'root' : 'next'}'),
          ),
        ),
      );
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push<void>(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(body: IndexedStack(index: 0, children: [tab(0), tab(1)])),
              ),
            ),
      );
      await tester.pumpAndSettle();
      for (final k in keys) {
        unawaited(k.currentState!.pushNamed('/next'));
      }
      await tester.pumpAndSettle();
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      for (final k in keys) {
        expect(k.currentState!.canPop(), isTrue);
      }
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      for (final k in keys) {
        expect(k.currentState!.canPop(), isTrue);
      }
    });

    testWidgets('dropping the scope from the tree releases back handling', (tester) async {
      final rig = UiRig();
      final enabled = ValueNotifier<bool>(true);
      addTearDown(enabled.dispose);
      final navKey = GlobalKey<NavigatorState>();
      await mount(
        tester,
        MaterialApp(
          navigatorKey: navKey,
          home: const Scaffold(body: Text(hostText)),
          builder: (context, child) => ValueListenableBuilder<bool>(
            valueListenable: enabled,
            builder: (_, on, _) => on ? VersionFloorScope(child: child) : child!,
          ),
        ),
      );
      unawaited(
        navKey.currentState!.push<void>(
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text(detail))),
        ),
      );
      await tester.pumpAndSettle();
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pumpAndSettle();
      enabled.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsNothing);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text(detail), findsNothing);
    });

    for (final entry in {
      'force update': 'force_update.json',
      'maintenance': 'maintenance.json',
      'soft update': 'soft_update.json',
    }.entries) {
      testWidgets('MaterialApp.router: back on ${entry.key}', (tester) async {
        final rig = UiRig();
        final delegate = _Delegate();
        await mount(
          tester,
          MaterialApp.router(
            routerDelegate: delegate,
            routeInformationParser: _Parser(),
            builder: (context, child) => VersionFloorScope(child: child),
          ),
        );
        await pushDetail(tester, delegate.navigatorKey!.currentState!);
        rig.script(entry.value);
        await rig.check(tester);
        await tester.pumpAndSettle();
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(find.text(detail), findsOneWidget);
        if (entry.key == 'soft update') {
          expect(find.text('Update available'), findsNothing);
        } else {
          expect(find.byKey(const ValueKey('vf-overlay')), findsOneWidget);
        }
      });
    }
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

    testWidgets('a slow response still gives one request per poll tick', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance.json');
      await rig.check(tester);
      for (var i = 0; i < 3; i++) {
        final gate = rig.transport.gate = Completer<void>();
        rig.script('maintenance.json');
        rig.clock.now += i == 0 ? 60000 : 55000;
        await tester.pump(const Duration(seconds: 60));
        expect(rig.transport.requests, hasLength(2 + i));
        rig.clock.now += 5000;
        gate.complete();
        await tester.pump();
        await tester.pump();
      }
      expect(rig.transport.requests, hasLength(4));
    });

    testWidgets('a poll tick sends a request even when less than the TTL has passed', (
      tester,
    ) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance.json');
      await rig.check(tester);
      rig.script('maintenance.json');
      rig.clock.now += 59000;
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      expect(rig.transport.requests, hasLength(2));
    });

    testWidgets('the force update screen does not poll', (tester) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('force_update.json');
      await rig.check(tester);
      await tester.pump(const Duration(seconds: 900));
      expect(rig.transport.requests, hasLength(1));
    });

    testWidgets('the maintenance poll pauses in the background and restarts on resume', (
      tester,
    ) async {
      final rig = UiRig();
      await mount(tester, rig.app());
      rig.script('maintenance.json');
      await rig.check(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      rig.script('maintenance.json');
      await tester.pump(const Duration(seconds: 180));
      expect(rig.transport.requests, hasLength(1));
      rig.transport.script.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      rig.script('maintenance.json');
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      expect(rig.transport.requests, hasLength(2));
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
    const hold = VfOptions(
      baseUrl: 'https://check.example.test',
      autoCheck: false,
      logLevel: VfLogLevel.none,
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
        final card = tester.getRect(find.byKey(const ValueKey('vf-card')));
        expect(card.top, greaterThanOrEqualTo(0), reason: name);
        expect(card.bottom, lessThanOrEqualTo(480), reason: name);
        expect(find.byType(SingleChildScrollView), findsOneWidget, reason: name);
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

  testWidgets('a Cupertino host with Material localizations keeps its own date format', (
    tester,
  ) async {
    final rig = UiRig();
    await tester.pumpWidget(
      CupertinoApp(
        localizationsDelegates: const [_HostMaterialDelegate()],
        home: const CupertinoPageScaffold(child: SizedBox.expand()),
        builder: (context, child) => VersionFloorScope(child: child),
      ),
    );
    rig.script('maintenance_with_link.json');
    await rig.check(tester);
    expect(find.textContaining('HOST-DATE'), findsOneWidget);
  });
}

class _HostMaterialDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _HostMaterialDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) async => _HostMaterial();

  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> old) => false;
}

class _HostMaterial extends DefaultMaterialLocalizations {
  @override
  String formatShortDate(DateTime date) => 'HOST-DATE';
}
