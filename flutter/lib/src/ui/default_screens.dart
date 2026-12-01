// ignore_for_file: public_member_api_docs
import 'package:flutter/material.dart';

import '../models.dart';
import 'vf_actions.dart';
import 'vf_theme.dart';

const double _minTarget = 48;
const double _maxContentWidth = 480;

/// Full-screen scrollable frame shared by the force update and maintenance screens.
class _Frame extends StatelessWidget {
  const _Frame({required this.theme, required this.title, required this.children});

  final VfResolvedTheme theme;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: ColoredBox(
        color: theme.backgroundColor,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (theme.logo != null) ...[
                          Center(child: theme.logo),
                          const SizedBox(height: 24),
                        ],
                        Semantics(
                          header: true,
                          child: Text(title, style: theme.titleStyle, textAlign: TextAlign.center),
                        ),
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
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, this.theme);

  final String text;
  final VfResolvedTheme theme;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Text(text, style: theme.messageStyle, textAlign: TextAlign.center),
  );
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

/// Default force update screen: not dismissible, one primary button.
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

class _VfForceUpdateScreenState extends State<VfForceUpdateScreen> {
  bool _failed = false;

  Future<void> _open() async {
    bool opened;
    try {
      opened = await widget.actions.openStore();
    } catch (_) {
      opened = false;
    }
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.decision.update;
    final theme = widget.theme;
    if (update == null) return const SizedBox.shrink();
    return _Frame(
      theme: theme,
      title: update.title,
      children: [
        _Message(update.message, theme),
        const SizedBox(height: 32),
        VfButton(label: update.primaryLabel ?? update.title, onPressed: _open, theme: theme),
        if (_failed) ...[
          const SizedBox(height: 16),
          Semantics(
            label: update.storeUrl,
            child: SelectableText(
              update.storeUrl,
              style: theme.messageStyle,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}

/// Default maintenance screen: not dismissible, optional end time and link.
class VfMaintenanceScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final maintenance = decision.maintenance;
    if (maintenance == null) return const SizedBox.shrink();
    final endsAt = maintenance.endsAt;
    final link = maintenance.link;
    return _Frame(
      theme: theme,
      title: maintenance.title,
      children: [
        _Message(maintenance.message, theme),
        if (endsAt != null) ...[
          const SizedBox(height: 16),
          Semantics(
            label: formatEnd(context, endsAt),
            excludeSemantics: true,
            child: Text(
              formatEnd(context, endsAt),
              style: theme.messageStyle,
              textAlign: TextAlign.center,
            ),
          ),
        ],
        if (link != null) ...[
          const SizedBox(height: 32),
          VfButton(label: link.label, onPressed: actions.openMaintenanceLink, theme: theme),
        ],
      ],
    );
  }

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

/// Default soft update dialog, drawn over a scrim.
class VfSoftUpdateDialog extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final update = decision.update;
    if (update == null) return const SizedBox.shrink();
    final secondary = update.secondaryLabel;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ModalBarrier(dismissible: false, color: Color(0x8A000000)),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: update.title,
                child: Material(
                  color: theme.backgroundColor,
                  elevation: 6,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (theme.logo != null) ...[
                            Center(child: theme.logo),
                            const SizedBox(height: 16),
                          ],
                          Semantics(
                            header: true,
                            child: Text(update.title, style: theme.titleStyle),
                          ),
                          const SizedBox(height: 12),
                          Text(update.message, style: theme.messageStyle),
                          const SizedBox(height: 24),
                          VfButton(
                            label: update.primaryLabel ?? update.title,
                            onPressed: actions.openStore,
                            theme: theme,
                          ),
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
