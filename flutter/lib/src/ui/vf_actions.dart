import 'package:flutter/widgets.dart';

import '../models.dart';
import '../version_floor.dart';

/// What a screen can do. Each call completes without throwing.
class VfActions {
  /// Creates the action set.
  const VfActions({
    required this.openStore,
    required this.dismissSoftUpdate,
    required this.openMaintenanceLink,
  });

  /// The actions of [VersionFloor.instance].
  factory VfActions.fromInstance() => VfActions(
    openStore: VersionFloor.instance.openStore,
    dismissSoftUpdate: VersionFloor.instance.dismissSoftUpdate,
    openMaintenanceLink: VersionFloor.instance.openMaintenanceLink,
  );

  /// Completes with false when the store could not be opened.
  final Future<bool> Function() openStore;

  /// Hides the soft update and remembers the dismissal.
  final Future<void> Function() dismissSoftUpdate;

  /// Completes with false when the link could not be opened.
  final Future<bool> Function() openMaintenanceLink;
}

/// Builds the screen of one state in place of the default.
typedef VfScreenBuilder =
    Widget Function(BuildContext context, VfDecision decision, VfActions actions);
