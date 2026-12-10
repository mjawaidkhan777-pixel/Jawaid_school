import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../l10n/l10n.dart';

/// Where the login token is kept. Production uses the phone's secure storage
/// (Android Keystore / iOS Keychain); tests use [MemoryTokenStore].
abstract class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureTokenStore implements TokenStore {
  const SecureTokenStore();
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemoryTokenStore implements TokenStore {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Login state for the whole app.
class Session extends ChangeNotifier {
  Session({required this.api, required this.store}) {
    api.onUnauthorized = () => signOut();
  }

  final ApiClient api;
  final TokenStore store;
  SessionUser? user;
  bool restoring = true;

  /// The school this app is set up for (name, logo, colour). Loaded before sign-in.
  School? school;

  static const _tokenKey = 'token';
  static const _userKey = 'user';
  static const _langKey = 'lang';

  /// The app's language: 'en' or 'ur'.
  String get language => Lang.code;

  /// Switches the whole app to [code] straight away, remembers it on this phone,
  /// and tells the school server so alerts arrive in the same language.
  Future<void> setLanguage(String code) async {
    if (!Lang.supported.contains(code) || code == Lang.code) return;
    Lang.code = code;
    notifyListeners();
    await store.write(_langKey, code);
    await _sendLanguage();
  }

  Future<void> _sendLanguage() async {
    if (!signedIn) return;
    try {
      await api.put('/me/language', {'language': Lang.code});
    } catch (_) {
      // Offline: the server is told next time the parent signs in.
    }
  }

  bool get signedIn => user != null && api.token != null;

  /// Loads the school's branding; keeps the last known copy when offline.
  Future<void> loadSchool() async {
    try {
      final j = await api.get('/auth/config') as Map<String, dynamic>;
      if (j['schoolId'] != null) {
        school = School.fromJson(j);
        await store.write('school', jsonEncode(school!.toJson()));
      }
    } catch (_) {
      final cached = await store.read('school');
      if (cached != null) {
        school = School.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      }
    }
    notifyListeners();
  }

  Future<void> restore() async {
    try {
      final lang = await store.read(_langKey);
      if (lang != null && Lang.supported.contains(lang)) Lang.code = lang;
    } catch (_) {}
    await loadSchool();
    try {
      final token = await store.read(_tokenKey);
      final rawUser = await store.read(_userKey);
      if (token != null && rawUser != null) {
        api.token = token;
        user = SessionUser.fromJson(
          jsonDecode(rawUser) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      // Corrupt storage: start signed out.
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  Future<void> signIn(String email, String password) async {
    if (school == null) await loadSchool();
    final schoolId = school?.id;
    if (schoolId == null) {
      throw ApiException(
        0,
        'school',
        tr('This app is not set up for a school yet. Please contact the school office.'),
      );
    }
    final res = await api.post('/auth/login', {
      'schoolId': schoolId,
      'email': email.trim(),
      'password': password,
    }) as Map<String, dynamic>;
    final u = SessionUser.fromJson(res['user'] as Map<String, dynamic>);
    if (u.role != 'parent') {
      throw ApiException(
        403,
        'role',
        tr('This app is for parents. Staff should use the school admin portal.'),
      );
    }
    api.token = res['token'] as String;
    user = u;
    await store.write(_tokenKey, api.token!);
    await store.write(_userKey, jsonEncode(u.toJson()));
    notifyListeners();
    await _sendLanguage();
  }

  Future<void> signOut() async {
    api.token = null;
    user = null;
    await store.delete(_tokenKey);
    await store.delete(_userKey);
    notifyListeners();
  }
}
