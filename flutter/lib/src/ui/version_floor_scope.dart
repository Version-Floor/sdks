import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../version_floor.dart';
import 'default_screens.dart';
import 'vf_actions.dart';
import 'vf_theme.dart';

const Duration _holdCap = Duration(seconds: 2);

/// Draws the force update, maintenance and soft update screens over the app.
///
/// Use it in `MaterialApp.builder` or `CupertinoApp.builder`. It sits above the
/// `Navigator`, so the screens are drawn in its own `Stack`, not with `showDialog`.
class VersionFloorScope extends StatefulWidget {
  /// Creates the gate widget.
  const VersionFloorScope({
    super.key,
    required this.child,
    this.theme,
    this.forceUpdateBuilder,
    this.softUpdateBuilder,
    this.maintenanceBuilder,
  });

  /// Host content shown below the gate.
  final Widget? child;

  /// Colors, text styles and logo of the default screens.
  final VfTheme? theme;

  /// Replaces the force update screen.
  final VfScreenBuilder? forceUpdateBuilder;

  /// Replaces the soft update screen.
  final VfScreenBuilder? softUpdateBuilder;

  /// Replaces the maintenance screen.
  final VfScreenBuilder? maintenanceBuilder;

  @override
  State<VersionFloorScope> createState() => _VersionFloorScopeState();
}

class _VersionFloorScopeState extends State<VersionFloorScope> with WidgetsBindingObserver {
  final VersionFloor _gate = VersionFloor.instance;
  late final VfActions _actions = VfActions.fromInstance();
  bool _background = false;
  Timer? _holdTimer;
  Timer? _pollTimer;
  Duration? _pollEvery;
  bool _holding = false;
  bool _hostCanPop = false;
  bool _announcedModal = false;
  final GlobalKey _hostKey = GlobalKey();
  final _BackEntry _backEntry = _BackEntry();
  Set<ModalRoute<Object?>> _entryRoutes = {};
  bool _dismissing = false;
  bool _syncQueued = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _gate.ensureResumeListener();
    _gate.decision.addListener(_onDecision);
    _holding = _gate.holdUntilFirstDecision;
    if (_holding) {
      _holdTimer = Timer(_holdCap, _release);
      _gate.firstResolved.addListener(_onFirstResolved);
      if (_gate.firstResolved.value) _release();
    }
    _syncPolling();
    _syncBackHandling();
    _backEntry.onBack = _onBack;
  }

  @override
  void dispose() {
    _gate.decision.removeListener(_onDecision);
    _gate.firstResolved.removeListener(_onFirstResolved);
    WidgetsBinding.instance.removeObserver(this);
    _holdTimer?.cancel();
    _pollTimer?.cancel();
    _backEntry.onBack = null;
    final routes = _entryRoutes;
    _entryRoutes = {};
    if (routes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => routes.forEach(_unregister));
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final background =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (background == _background) return;
    _background = background;
    _syncPolling();
  }

  VfDecision get _decision => _gate.decision.value;

  bool get _blocking =>
      _decision.status == VfStatus.forceUpdate && _decision.update != null ||
      _decision.status == VfStatus.maintenance && _decision.maintenance != null;

  bool get _softVisible =>
      _decision.status == VfStatus.softUpdate && _decision.shouldPrompt && _decision.update != null;

  void _onFirstResolved() {
    if (_gate.firstResolved.value) _release();
  }

  void _release() {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (!_holding || !mounted) return;
    setState(() => _holding = false);
  }

  void _onDecision() {
    if (!mounted) return;
    if (_holding && _decision.status != VfStatus.ok) _release();
    _syncPolling();
    setState(() {});
    _syncBackHandling();
  }

  /// Polls every `ttl_seconds` while the maintenance screen is visible (not in the background).
  void _syncPolling() {
    final wanted =
        !_background && _decision.status == VfStatus.maintenance && _decision.maintenance != null
        ? _gate.cacheTtl
        : null;
    if (wanted == _pollEvery && (wanted == null) == (_pollTimer == null)) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _pollEvery = wanted;
    if (wanted == null || wanted <= Duration.zero) return;
    _pollTimer = Timer.periodic(wanted, (_) => unawaited(_gate.check(force: true)));
  }

  /// Tells the platform the framework consumes back while a modal screen is up.
  void _syncBackHandling() {
    final modal = _blocking || _softVisible;
    if (modal == _announcedModal) return;
    _announcedModal = modal;
    _queueSync();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NavigationNotification(canHandlePop: modal || _hostCanPop).dispatch(context);
    });
  }

  /// Every Navigator in the host subtree, nested ones included.
  List<NavigatorState> _findNavigators() {
    final found = <NavigatorState>[];
    void visit(Element element) {
      if (element is StatefulElement && element.state is NavigatorState) {
        found.add(element.state as NavigatorState);
      }
      element.visitChildren(visit);
    }

    (_hostKey.currentContext as Element?)?.visitChildren(visit);
    return found;
  }

  /// The top route of [navigator]; `popUntil` stops at once when the test passes, so nothing pops.
  ModalRoute<Object?>? _topRoute(NavigatorState navigator) {
    Route<dynamic>? top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    final route = top;
    return route is ModalRoute<Object?> ? route : null;
  }

  void _onBack() {
    if (!_softVisible || _dismissing) return;
    _dismissing = true;
    unawaited(_actions.dismissSoftUpdate().whenComplete(() => _dismissing = false));
  }

  void _unregister(ModalRoute<Object?> route) {
    if (route.isActive) route.unregisterPopEntry(_backEntry);
  }

  void _queueSync() {
    if (_syncQueued) return;
    _syncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncQueued = false;
      if (mounted) _syncBackEntry();
    });
  }

  /// Keeps a pop entry on the top route of every host Navigator so back pops nothing.
  void _syncBackEntry() {
    final wanted = <ModalRoute<Object?>>{};
    if (_blocking || _softVisible) {
      for (final navigator in _findNavigators()) {
        final route = _topRoute(navigator);
        if (route != null) wanted.add(route);
      }
    }
    _entryRoutes.difference(wanted).forEach(_unregister);
    for (final route in wanted.difference(_entryRoutes)) {
      route.registerPopEntry(_backEntry);
    }
    _entryRoutes = wanted;
  }

  @override
  Future<bool> didPopRoute() async {
    if (_blocking) return true;
    if (_softVisible) {
      _onBack();
      return true;
    }
    return false;
  }

  bool _onNavigation(NavigationNotification notification) {
    _queueSync();
    _hostCanPop = notification.canHandlePop;
    if (!(_blocking || _softVisible)) return false;
    NavigationNotification(canHandlePop: true).dispatch(context);
    return true;
  }

  Widget? _screen(BuildContext context) {
    final decision = _decision;
    final widget = this.widget;
    final theme = VfResolvedTheme.of(context, widget.theme);
    if (_blocking && decision.status == VfStatus.forceUpdate) {
      final custom = widget.forceUpdateBuilder;
      return custom != null
          ? custom(context, decision, _actions)
          : VfForceUpdateScreen(decision: decision, actions: _actions, theme: theme);
    }
    if (_blocking) {
      final custom = widget.maintenanceBuilder;
      return custom != null
          ? custom(context, decision, _actions)
          : VfMaintenanceScreen(decision: decision, actions: _actions, theme: theme);
    }
    if (_softVisible) {
      final custom = widget.softUpdateBuilder;
      return custom != null
          ? custom(context, decision, _actions)
          : VfSoftUpdateDialog(decision: decision, actions: _actions, theme: theme);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_holding) {
      return ColoredBox(color: VfResolvedTheme.hostBackground(context));
    }
    final screen = _screen(context);
    final inert = screen != null;
    _queueSync();
    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          key: const ValueKey('vf-host-semantics'),
          excluding: inert,
          child: IgnorePointer(
            key: const ValueKey('vf-host-pointer'),
            ignoring: inert,
            child: ExcludeFocus(
              key: const ValueKey('vf-host-focus'),
              excluding: _blocking,
              child: KeyedSubtree(key: _hostKey, child: widget.child ?? const SizedBox.shrink()),
            ),
          ),
        ),
        if (screen != null) _Overlay(key: const ValueKey('vf-overlay'), child: screen),
      ],
    );
    content = NotificationListener<NavigationNotification>(
      onNotification: _onNavigation,
      child: content,
    );
    return content;
  }
}

class _BackEntry extends PopEntry<Object?> {
  @override
  final canPopNotifier = ValueNotifier<bool>(false);

  VoidCallback? onBack;

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) onBack?.call();
  }
}

/// Gives custom and default screens a Material ancestor and Material localizations.
class _Overlay extends StatelessWidget {
  const _Overlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget body = Material(type: MaterialType.transparency, child: child);
    if (!VfResolvedTheme.hostIsMaterial(context)) {
      body = Localizations.override(
        context: context,
        delegates: const [
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        child: body,
      );
    }
    return body;
  }
}
