// ignore_for_file: public_member_api_docs
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import 'vf_actions.dart';
import 'vf_theme.dart';

const double _minTarget = 48;
const double _maxContentWidth = 400;

/// Centered card over a dim scrim, shared by all three default screens; the app stays visible behind.
class _Card extends StatelessWidget {
  const _Card({required this.theme, required this.title, required this.children});

  final VfResolvedTheme theme;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ModalBarrier(dismissible: false, color: Color(0x8A000000)),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: title,
                  child: Material(
                    key: const ValueKey('vf-card'),
                    color: theme.backgroundColor,
                    elevation: 6,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (theme.logo != null) ...[
                            Center(child: theme.logo),
                            const SizedBox(height: 16),
                          ],
                          Semantics(header: true, child: _WrapText(title, theme.titleStyle)),
                          ...children,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, this.theme);

  final String text;
  final VfResolvedTheme theme;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 12), child: _WrapText(text, theme.messageStyle));
}

/// Text that wraps on word boundaries; shrinks the font only when a single word is wider than the line.
class _WrapText extends StatelessWidget {
  const _WrapText(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(
      builder: (context, constraints) {
        var factor = 1.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          if (word.isEmpty) continue;
          final painter = TextPainter(
            text: TextSpan(text: word, style: resolved),
            textDirection: direction,
            textScaler: scaler,
          )..layout();
          if (painter.width > constraints.maxWidth) {
            factor = math.min(factor, constraints.maxWidth / painter.width);
          }
          painter.dispose();
        }
        if (factor >= 1) return Text(text, style: style);
        final size = (resolved.fontSize ?? 14) * math.max(factor * 0.97, 0.5);
        return Text(text, style: style.copyWith(fontSize: size));
      },
    );
  }
}

/// Filled button, at least 48 logical pixels high, with a semantics label.
class VfButton extends StatelessWidget {
  const VfButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.theme,
    this.primary = true,
  });

  final String label;
  final VoidCallback onPressed;
  final VfResolvedTheme theme;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(_minTarget, _minTarget)),
      tapTargetSize: MaterialTapTargetSize.padded,
      backgroundColor: WidgetStatePropertyAll(primary ? theme.accentColor : null),
      foregroundColor: WidgetStatePropertyAll(primary ? theme.onAccentColor : theme.accentColor),
      textStyle: WidgetStatePropertyAll(theme.buttonTextStyle),
    );
    final text = Text(label, textAlign: TextAlign.center);
    return primary
        ? FilledButton(onPressed: onPressed, style: style, child: text)
        : TextButton(onPressed: onPressed, style: style, child: text);
  }
}

/// Default force update dialog: not dismissible, one primary button.
class VfForceUpdateScreen extends StatefulWidget {
  const VfForceUpdateScreen({
    super.key,
    required this.decision,
    required this.actions,
    required this.theme,
  });

  final VfDecision decision;
  final VfActions actions;
  final VfResolvedTheme theme;

  @override
  State<VfForceUpdateScreen> createState() => _VfForceUpdateScreenState();
}

/// Runs an open action and remembers whether it failed, so the screen can show the URL.
mixin _OpenFeedback<T extends StatefulWidget> on State<T> {
  bool failed = false;

  Future<void> tryOpen(Future<bool> Function() action) async {
    bool opened;
    try {
      opened = await action();
    } catch (_) {
      opened = false;
    }
    if (mounted) setState(() => failed = !opened);
  }
}

Widget _urlFallback(String url, VfResolvedTheme theme) => Padding(
  padding: const EdgeInsets.only(top: 16),
  child: Semantics(
    label: url,
    child: SelectableText(url, style: theme.messageStyle),
  ),
);

class _VfForceUpdateScreenState extends State<VfForceUpdateScreen> with _OpenFeedback {
  Future<void> _open() => tryOpen(widget.actions.openStore);

  @override
  Widget build(BuildContext context) {
    final update = widget.decision.update;
    final theme = widget.theme;
    if (update == null) return const SizedBox.shrink();
    return _Card(
      theme: theme,
      title: update.title,
      children: [
        _Message(update.message, theme),
        const SizedBox(height: 24),
        VfButton(label: update.primaryLabel ?? update.title, onPressed: _open, theme: theme),
        if (failed) _urlFallback(update.storeUrl, theme),
      ],
    );
  }
}

/// Default maintenance dialog: not dismissible, optional end time and link.
class VfMaintenanceScreen extends StatefulWidget {
  const VfMaintenanceScreen({
    super.key,
    required this.decision,
    required this.actions,
    required this.theme,
  });

  final VfDecision decision;
  final VfActions actions;
  final VfResolvedTheme theme;

  @override
  State<VfMaintenanceScreen> createState() => _VfMaintenanceScreenState();

  /// Date and time in the device locale and time zone, with no added words.
  static String formatEnd(BuildContext context, DateTime endsAt) {
    final local = endsAt.toLocal();
    final l10n = MaterialLocalizations.of(context);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${l10n.formatShortDate(local)} $time';
  }
}

class _VfMaintenanceScreenState extends State<VfMaintenanceScreen> with _OpenFeedback {
  @override
  Widget build(BuildContext context) {
    final decision = widget.decision;
    final theme = widget.theme;
    final maintenance = decision.maintenance;
    if (maintenance == null) return const SizedBox.shrink();
    final endsAt = maintenance.endsAt;
    final link = maintenance.link;
    return _Card(
      theme: theme,
      title: maintenance.title,
      children: [
        _Message(maintenance.message, theme),
        if (endsAt != null) ...[
          const SizedBox(height: 16),
          Semantics(
            label: VfMaintenanceScreen.formatEnd(context, endsAt),
            excludeSemantics: true,
            child: Text(VfMaintenanceScreen.formatEnd(context, endsAt), style: theme.messageStyle),
          ),
        ],
        if (link != null) ...[
          const SizedBox(height: 24),
          VfButton(
            label: link.label,
            onPressed: () => tryOpen(widget.actions.openMaintenanceLink),
            theme: theme,
          ),
          if (failed) _urlFallback(link.url, theme),
        ],
      ],
    );
  }
}

/// Default soft update dialog, drawn over a scrim.
class VfSoftUpdateDialog extends StatefulWidget {
  const VfSoftUpdateDialog({
    super.key,
    required this.decision,
    required this.actions,
    required this.theme,
  });

  final VfDecision decision;
  final VfActions actions;
  final VfResolvedTheme theme;

  @override
  State<VfSoftUpdateDialog> createState() => _VfSoftUpdateDialogState();
}

class _VfSoftUpdateDialogState extends State<VfSoftUpdateDialog> with _OpenFeedback {
  @override
  Widget build(BuildContext context) {
    final decision = widget.decision;
    final actions = widget.actions;
    final theme = widget.theme;
    final update = decision.update;
    if (update == null) return const SizedBox.shrink();
    final secondary = update.secondaryLabel;
    return _Card(
      theme: theme,
      title: update.title,
      children: [
        _Message(update.message, theme),
        const SizedBox(height: 24),
        VfButton(
          label: update.primaryLabel ?? update.title,
          onPressed: () => tryOpen(actions.openStore),
          theme: theme,
        ),
        if (failed) _urlFallback(update.storeUrl, theme),
        if (secondary != null) ...[
          const SizedBox(height: 8),
          VfButton(
            label: secondary,
            onPressed: actions.dismissSoftUpdate,
            theme: theme,
            primary: false,
          ),
        ],
      ],
    );
  }
}
