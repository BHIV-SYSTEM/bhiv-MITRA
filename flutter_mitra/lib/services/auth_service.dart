import 'dart:convert';
import '../core/api_client.dart';
import '../core/auth_storage.dart';
import '../core/constants.dart';
import '../models/user_session.dart';

class AuthService {
  final ApiClient _apiClient;
  final AuthStorage _authStorage;

  AuthService({
    ApiClient? apiClient,
    AuthStorage? authStorage,
  })  : _apiClient = apiClient ?? ApiClient(),
        _authStorage = authStorage ?? AuthStorage();

  Future<UserSession?> login({
    required String email,
    required String password,
  }) async {
    final response = await _apiClient.post(
      MitraConstants.loginEndpoint,
      body: {
        'email': email,
        'password': password,
      },
      includeAuth: false,
    );

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode == 200) {
      final token = data['access_token'] ?? data['token'];
      if (token != null) {
        final session = UserSession.fromJson(data, token);
        await _authStorage.saveAuth(
          token: token,
          userId: session.userId,
          userName: session.name,
        );
        return session;
      }
    }
    throw ApiException(
      statusCode: response.statusCode,
      message: data['detail'] ?? data['error'] ?? 'Authentication failed.',
    );
  }

  Future<UserSession?> signup({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _apiClient.post(
      MitraConstants.signupEndpoint,
      body: {
        'name': name,
        'email': email,
        'password': password,
      },
      includeAuth: false,
    );

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final token = data['access_token'] ?? data['token'];
      if (token != null) {
        final session = UserSession.fromJson(data, token);
        await _authStorage.saveAuth(
          token: token,
          userId: session.userId,
          userName: session.name,
        );
        return session;
      }
    }
    throw ApiException(
      statusCode: response.statusCode,
      message: data['detail'] ?? data['error'] ?? 'Signup failed.',
    );
  }

  Future<UserSession> continueAsGuest() async {
    try {
      final response = await _apiClient.post(
        MitraConstants.guestEndpoint,
        body: {'platform': 'flutter_mobile'},
        includeAuth: false,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final token = data['token'] ?? data['access_token'] ?? '';
        final user = data['user'] ?? {};
        final userId = user['id']?.toString() ?? data['user_id']?.toString() ?? 'guest_user';
        final session = UserSession(
          userId: userId,
          email: user['email']?.toString() ?? 'guest@mitra.blackholeinfiverse.com',
          name: user['name']?.toString() ?? 'Guest User',
          token: token,
          isGuest: true,
        );
        await _authStorage.saveAuth(
          token: token,
          userId: session.userId,
          userName: session.name,
        );
        return session;
      }
    } catch (_) {}

    final guestToken = 'guest_offline_${DateTime.now().millisecondsSinceEpoch}';
    final session = UserSession(
      userId: 'guest_user',
      email: 'guest@mitra.ai',
      name: 'Guest User',
      token: guestToken,
      isGuest: true,
    );
    await _authStorage.saveAuth(token: guestToken, userId: session.userId, userName: session.name);
    return session;
  }

  Future<void> logout() async {
    try {
      await _apiClient.post('/api/auth/logout', body: {});
    } catch (_) {}
    await _authStorage.clear();
  }

  Future<String?> getSavedToken() async => await _authStorage.getToken();
  Future<String?> getSavedUserId() async => await _authStorage.getUserId();
  Future<String?> getSavedUserName() async => await _authStorage.getUserName();
}
