import 'package:flutter/widgets.dart';

import '../models.dart';
import '../version_gate.dart';

/// What a screen can do. Each call completes without throwing.
class VgActions {
  const VgActions({
    required this.openStore,
    required this.dismissSoftUpdate,
    required this.openMaintenanceLink,
  });

  /// The actions of [VersionGate.instance].
  factory VgActions.fromInstance() => VgActions(
    openStore: VersionGate.instance.openStore,
    dismissSoftUpdate: VersionGate.instance.dismissSoftUpdate,
    openMaintenanceLink: VersionGate.instance.openMaintenanceLink,
  );

  /// Completes with false when the store could not be opened.
  final Future<bool> Function() openStore;
  final Future<void> Function() dismissSoftUpdate;

  /// Completes with false when the link could not be opened.
  final Future<bool> Function() openMaintenanceLink;
}

/// Builds the screen of one state in place of the default.
typedef VgScreenBuilder =
    Widget Function(BuildContext context, VgDecision decision, VgActions actions);
