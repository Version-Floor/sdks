import 'package:flutter/material.dart';
import 'package:versionfloor/versionfloor.dart';

/// Options with every default spelled out.
void configureWithOptions() {
  VersionFloor.configure(
    'vf_pub_your_app_key',
    options: VfOptions(
      baseUrl: vfExampleBaseUrl,
      requestTimeout: const Duration(seconds: 5),
      autoCheck: true,
      enabled: true,
      holdUntilFirstDecision: false,
      logLevel: VfLogLevel.warning,
      onError: (error, stackTrace) => debugPrint('versionfloor: $error'),
    ),
  );
}

/// Placeholder; use the decision host of your account.
const String vfExampleBaseUrl = 'https://check.versionfloor.invalid';

/// Reads the decision without the gate widget.
void listenHeadless() {
  VersionFloor.instance.decision.addListener(() {
    final decision = VersionFloor.instance.decision.value;
    if (decision.status == VfStatus.forceUpdate) {
      debugPrint('blocked: ${decision.update?.title}');
    }
  });
}

/// Replaces the force update screen with your own.
Widget gateWithCustomBuilder(Widget? child) {
  return VersionFloorScope(
    theme: const VfTheme(accentColor: Colors.indigo),
    forceUpdateBuilder: (context, decision, actions) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: actions.openStore,
          child: Text(decision.update?.primaryLabel ?? 'Update'),
        ),
      ),
    ),
    child: child,
  );
}
