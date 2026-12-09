import 'package:shared_preferences/shared_preferences.dart';

/// Persists the "Recordarme" choice. When false, the session ends on the next app start.
class RememberMeStore {
  new(this._prefs);

  static const _key = 'auth.remember_me';
  final SharedPreferencesAsync _prefs;

  Future<bool> read() async => await _prefs.getBool(_key) ?? true;
  Future<void> write({required bool value}) => _prefs.setBool(_key, value);
}
