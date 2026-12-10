import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'models.dart';
import 'storage.dart';
import '../l10n/l10n.dart';

const staffRoles = {'gate', 'canteen', 'admin', 'teacher'};

/// Staff login. Parents and accountants are refused: they have their own apps.
class Session extends ChangeNotifier {
  Session({required this.api, required this.store}) {
    api.onUnauthorized = () => signOut();
  }

  final ApiClient api;
  final KeyValueStore store;
  StaffUser? user;
  bool restoring = true;

  bool get signedIn => user != null && api.token != null;

  /// The app's language: 'en' or 'ur'.
  String get language => Lang.code;

  /// Switches the whole app to [code] straight away, remembers it on this phone,
  /// and tells the school server (help guides follow it).
  Future<void> setLanguage(String code) async {
    if (!Lang.supported.contains(code) || code == Lang.code) return;
    Lang.code = code;
    notifyListeners();
    await store.write('lang', code);
    await _sendLanguage();
  }

  Future<void> _sendLanguage() async {
    if (!signedIn) return;
    try {
      await api.put('/me/language', {'language': Lang.code});
    } catch (_) {
      // Offline: sent again at the next sign-in.
    }
  }

  Future<void> restore() async {
    try {
      final lang = await store.read('lang');
      if (lang != null && Lang.supported.contains(lang)) Lang.code = lang;
    } catch (_) {}
    try {
      final token = await store.read('token');
      final raw = await store.read('user');
      if (token != null && raw != null) {
        api.token = token;
        user = StaffUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (_) {
      // Corrupt storage: start signed out.
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  Future<void> signIn(String email, String password) async {
    final config = await api.get('/auth/config') as Map<String, dynamic>;
    final schoolId = config['schoolId'] as String?;
    if (schoolId == null) throw ApiException(0, 'school', tr('This device is not set up for a school yet. Ask the school office.'));
    final res = await api.post('/auth/login', {'schoolId': schoolId, 'email': email.trim(), 'password': password}) as Map<String, dynamic>;
    final u = StaffUser.fromJson(res['user'] as Map<String, dynamic>);
    if (!staffRoles.contains(u.role)) {
      throw ApiException(403, 'role', tr('This app is for teachers, gate, bus and canteen staff. Parents should use the School Parent app.'));
    }
    api.token = res['token'] as String;
    user = u;
    await store.write('token', api.token!);
    await store.write('user', jsonEncode(u.toJson()));
    notifyListeners();
    await _sendLanguage();
  }

  Future<void> signOut() async {
    api.token = null;
    user = null;
    await store.delete('token');
    await store.delete('user');
    notifyListeners();
  }
}
