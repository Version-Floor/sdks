import 'package:flutter/material.dart';

import 'app.dart';

const _baseUrl = String.fromEnvironment('VG_BASE_URL');
const _appKey = String.fromEnvironment('VG_APP_KEY');
const _appVersion = String.fromEnvironment('VG_APP_VERSION');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runExample(baseUrl: _baseUrl, appKey: _appKey, appVersion: _appVersion);
}
