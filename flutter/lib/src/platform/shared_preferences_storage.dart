// ignore_for_file: public_member_api_docs
import 'package:shared_preferences/shared_preferences.dart';

import '../interfaces.dart';

class SharedPreferencesStorage implements VfStorage {
  SharedPreferencesAsync? _prefs;

  SharedPreferencesAsync get _p => _prefs ??= SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _p.getString(key);

  @override
  Future<void> write(String key, String value) => _p.setString(key, value);

  @override
  Future<void> remove(String key) => _p.remove(key);
}
