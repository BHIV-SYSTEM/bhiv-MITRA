class UserSession {
  final String userId;
  final String email;
  final String name;
  final String token;
  final bool isGuest;

  UserSession({
    required this.userId,
    required this.email,
    required this.name,
    required this.token,
    this.isGuest = false,
  });

  factory UserSession.fromJson(Map<String, dynamic> json, String token) {
    final user = json['user'] ?? json;
    return UserSession(
      userId: user['id']?.toString() ?? user['user_id']?.toString() ?? 'guest',
      email: user['email'] ?? '',
      name: user['name'] ?? user['full_name'] ?? 'Mitra User',
      token: token,
      isGuest: user['is_guest'] ?? false,
    );
  }
}
