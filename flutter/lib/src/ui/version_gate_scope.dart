import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../version_gate.dart';
import 'default_screens.dart';
import 'vg_actions.dart';
import 'vg_theme.dart';

const Duration _holdCap = Duration(seconds: 2);

/// Draws the force update, maintenance and soft update screens over the app.
///
/// Use it in `MaterialApp.builder` or `CupertinoApp.builder`. It sits above the
/// `Navigator`, so the screens are drawn in its own `Stack`, not with `showDialog`.
class VersionGateScope extends StatefulWidget {
  const VersionGateScope({
    super.key,
    required this.child,
    this.theme,
    this.forceUpdateBuilder,
    this.softUpdateBuilder,
    this.maintenanceBuilder,
  });

  final Widget? child;
  final VgTheme? theme;
  final VgScreenBuilder? forceUpdateBuilder;
  final VgScreenBuilder? softUpdateBuilder;
  final VgScreenBuilder? maintenanceBuilder;

  @override
  State<VersionGateScope> createState() => _VersionGateScopeState();
}

class _VersionGateScopeState extends State<VersionGateScope> with WidgetsBindingObserver {
  final VersionGate _gate = VersionGate.instance;
  late final VgActions _actions = VgActions.fromInstance();
  late final AppLifecycleListener _lifecycle;
  Timer? _holdTimer;
  Timer? _pollTimer;
  Duration? _pollEvery;
  bool _holding = false;
  bool _hostCanPop = false;
  bool _announcedModal = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_gate.check()));
    _gate.decision.addListener(_onDecision);
    _holding = _gate.holdUntilFirstDecision;
    if (_holding) {
      _holdTimer = Timer(_holdCap, _release);
      _gate.firstResolved.addListener(_onFirstResolved);
      if (_gate.firstResolved.value) _release();
    }
    _syncPolling();
    _syncBackHandling();
  }

  @override
  void dispose() {
    _gate.decision.removeListener(_onDecision);
    _gate.firstResolved.removeListener(_onFirstResolved);
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    _holdTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  VgDecision get _decision => _gate.decision.value;

  bool get _blocking =>
      _decision.status == VgStatus.forceUpdate && _decision.update != null ||
      _decision.status == VgStatus.maintenance && _decision.maintenance != null;

  bool get _softVisible =>
      _decision.status == VgStatus.softUpdate && _decision.shouldPrompt && _decision.update != null;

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
    if (_holding && _decision.status != VgStatus.ok) _release();
    _syncPolling();
    setState(() {});
    _syncBackHandling();
  }

  /// Polls every `ttl_seconds` while the maintenance screen is visible.
  void _syncPolling() {
    final wanted = _decision.status == VgStatus.maintenance && _decision.maintenance != null
        ? _gate.cacheTtl
        : null;
    if (wanted == _pollEvery && (wanted == null) == (_pollTimer == null)) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _pollEvery = wanted;
    if (wanted == null || wanted <= Duration.zero) return;
    _pollTimer = Timer.periodic(wanted, (_) => unawaited(_gate.check()));
  }

  /// Tells the platform the framework consumes back while a modal screen is up.
  void _syncBackHandling() {
    final modal = _blocking || _softVisible;
    if (modal == _announcedModal) return;
    _announcedModal = modal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NavigationNotification(canHandlePop: modal || _hostCanPop).dispatch(context);
    });
  }

  @override
  Future<bool> didPopRoute() async {
    if (_blocking) return true;
    if (_softVisible) {
      unawaited(_actions.dismissSoftUpdate());
      return true;
    }
    return false;
  }

  bool _onNavigation(NavigationNotification notification) {
    _hostCanPop = notification.canHandlePop;
    if (!(_blocking || _softVisible)) return false;
    NavigationNotification(canHandlePop: true).dispatch(context);
    return true;
  }

  Widget? _screen(BuildContext context) {
    final decision = _decision;
    final widget = this.widget;
    final theme = VgResolvedTheme.of(context, widget.theme);
    if (_blocking && decision.status == VgStatus.forceUpdate) {
      final custom = widget.forceUpdateBuilder;
      return custom != null
          ? custom(context, decision, _actions)
          : VgForceUpdateScreen(decision: decision, actions: _actions, theme: theme);
    }
    if (_blocking) {
      final custom = widget.maintenanceBuilder;
      return custom != null
          ? custom(context, decision, _actions)
          : VgMaintenanceScreen(decision: decision, actions: _actions, theme: theme);
    }
    if (_softVisible) {
      final custom = widget.softUpdateBuilder;
      return custom != null
          ? custom(context, decision, _actions)
          : VgSoftUpdateDialog(decision: decision, actions: _actions, theme: theme);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_holding) {
      return ColoredBox(color: VgResolvedTheme.hostBackground(context));
    }
    final screen = _screen(context);
    final inert = screen != null;
    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          key: const ValueKey('vg-host-semantics'),
          excluding: inert,
          child: IgnorePointer(
            key: const ValueKey('vg-host-pointer'),
            ignoring: inert,
            child: widget.child ?? const SizedBox.shrink(),
          ),
        ),
        if (screen != null) _Overlay(key: const ValueKey('vg-overlay'), child: screen),
      ],
    );
    content = NotificationListener<NavigationNotification>(
      onNotification: _onNavigation,
      child: content,
    );
    return content;
  }
}

/// Gives custom and default screens a Material ancestor and Material localizations.
class _Overlay extends StatelessWidget {
  const _Overlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget body = Material(type: MaterialType.transparency, child: child);
    if (!VgResolvedTheme.hostIsMaterial(context)) {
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
