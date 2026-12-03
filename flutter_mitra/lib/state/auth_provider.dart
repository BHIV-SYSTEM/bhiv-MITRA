import 'package:flutter/foundation.dart';
import '../models/user_session.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService;

  UserSession? _session;
  bool _isLoading = false;
  String? _errorMessage;

  AuthProvider({AuthService? authService}) : _authService = authService ?? AuthService();

  UserSession? get session => _session;
  String get userId => _session?.userId ?? 'guest_user';
  String get userName => _session?.name ?? 'Guest User';
  bool get isAuthenticated => _session != null;
  bool get isGuest => _session?.isGuest ?? true;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> initSession() async {
    _isLoading = true;
    notifyListeners();

    final token = await _authService.getSavedToken();
    final savedUid = await _authService.getSavedUserId();
    final savedName = await _authService.getSavedUserName();

    if (token != null && token.isNotEmpty && savedUid != null) {
      _session = UserSession(
        userId: savedUid,
        email: 'user@mitra.ai',
        name: savedName ?? 'Mitra User',
        token: token,
        isGuest: savedUid.startsWith('guest'),
      );
    } else {
      // Auto-start guest session just like the web app
      _session = await _authService.continueAsGuest();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _session = await _authService.login(email: email, password: password);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('ApiException [0]: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signup(String name, String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _session = await _authService.signup(name: name, email: email, password: password);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('ApiException [0]: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> continueAsGuest() async {
    _isLoading = true;
    notifyListeners();
    _session = await _authService.continueAsGuest();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> logout() async {
    await _authService.logout();
    _session = await _authService.continueAsGuest();
    notifyListeners();
  }
}
