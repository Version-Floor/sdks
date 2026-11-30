import 'package:flutter/material.dart';

import 'app.dart';

const _baseUrl = String.fromEnvironment('VF_BASE_URL');
const _appKey = String.fromEnvironment('VF_APP_KEY');
const _appVersion = String.fromEnvironment('VF_APP_VERSION');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runExample(baseUrl: _baseUrl, appKey: _appKey, appVersion: _appVersion);
}
