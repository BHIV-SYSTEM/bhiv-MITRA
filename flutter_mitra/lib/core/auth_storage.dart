import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthStorage {
  static const _storage = FlutterSecureStorage();
  static const _keyToken = 'mitra_auth_token';
  static const _keyUserId = 'mitra_user_id';
  static const _keyUserName = 'mitra_user_name';

  Future<void> saveAuth({
    required String token,
    required String userId,
    String? userName,
  }) async {
    await _storage.write(key: _keyToken, value: token);
    await _storage.write(key: _keyUserId, value: userId);
    if (userName != null) {
      await _storage.write(key: _keyUserName, value: userName);
    }
  }

  static Future<void> saveSession({
    required String token,
    required String userId,
    String? userName,
  }) async {
    await _storage.write(key: _keyToken, value: token);
    await _storage.write(key: _keyUserId, value: userId);
    if (userName != null) {
      await _storage.write(key: _keyUserName, value: userName);
    }
  }

  Future<String?> getToken() async {
    return await _storage.read(key: _keyToken);
  }

  static Future<String?> getStaticToken() async {
    return await _storage.read(key: _keyToken);
  }

  Future<String?> getUserId() async {
    return await _storage.read(key: _keyUserId);
  }

  Future<String?> getUserName() async {
    return await _storage.read(key: _keyUserName);
  }

  Future<void> clear() async {
    await _storage.delete(key: _keyToken);
    await _storage.delete(key: _keyUserId);
    await _storage.delete(key: _keyUserName);
  }
}
