import 'package:flutter/material.dart';
import 'package:versionfloor/versionfloor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  VersionFloor.configure('vf_pub_your_app_key');
  runApp(const MyApp());
}

/// Wraps the app in the gate so the update and maintenance screens can cover it.
class MyApp extends StatelessWidget {
  /// Creates the example app.
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      builder: (context, child) => VersionFloorScope(child: child),
      home: const Scaffold(body: Center(child: Text('Hello'))),
    );
  }
}
