import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/chat_message.dart';
import '../services/companion_service.dart';
import '../services/voice_service.dart';

class MitraAvatarPreset {
  final String id;
  final String name;
  final String badge;
  final String assetPath;

  const MitraAvatarPreset({
    required this.id,
    required this.name,
    required this.badge,
    required this.assetPath,
  });
}

class ChatProvider extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  static const _historyKey = 'mitra_chat_sessions_v1';

  static const List<MitraAvatarPreset> avatarPresets = [
    MitraAvatarPreset(
      id: 'official-robot',
      name: 'Robot',
      badge: 'Official Robot',
      assetPath: 'assets/avatars/official_robot.png',
    ),
    MitraAvatarPreset(
      id: 'quantum-orb',
      name: 'Quantum Orb',
      badge: 'Quantum Core',
      assetPath: 'assets/avatars/quantum_orb.png',
    ),
    MitraAvatarPreset(
      id: 'cyber-holo',
      name: 'Cyber Hologram',
      badge: 'Neon Cyber',
      assetPath: 'assets/avatars/cyber_holo.png',
    ),
    MitraAvatarPreset(
      id: 'cosmic-sphere',
      name: 'Cosmic AI',
      badge: 'Cosmic Universe',
      assetPath: 'assets/avatars/cosmic_sphere.png',
    ),
  ];

  final CompanionService _companionService;
  final VoiceService _voiceService;

  String _activeAvatarPath = 'assets/avatars/official_robot.png';
  final List<ChatMessage> _messages = [];
  final List<ChatSession> _sessions = [];
  String _activeSessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';

  List<String> _quickPrompts = const [
    'What is on my schedule today?',
    'Show my pending tasks',
    'Set a reminder for 6 PM',
    'Summarize my productivity',
  ];
  bool _isLoading = false;
  String? _error;

  ChatProvider({
    CompanionService? companionService,
    VoiceService? voiceService,
  })  : _companionService = companionService ?? CompanionService(),
        _voiceService = voiceService ?? VoiceService();

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<ChatSession> get sessions => List.unmodifiable(_sessions);
  String get activeSessionId => _activeSessionId;
  List<String> get quickPrompts => _quickPrompts;
  String get activeAvatarPath => _activeAvatarPath;
  bool get isLoading => _isLoading;
  String? get error => _error;
  VoiceService get voiceService => _voiceService;

  void setAvatar(String assetPath) {
    _activeAvatarPath = assetPath;
    notifyListeners();
  }

  /// Load all saved chat sessions from persistent device storage
  Future<void> loadSavedSessions() async {
    try {
      final raw = await _storage.read(key: _historyKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _sessions
          ..clear()
          ..addAll(
            decoded.whereType<Map<String, dynamic>>().map(ChatSession.fromJson),
          );
        _sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveCurrentSession() async {
    final hasUserMsg = _messages.any((m) => m.isUser);
    if (!hasUserMsg) return;

    final firstUserMsg = _messages.firstWhere((m) => m.isUser).content.trim();
    final title = firstUserMsg.length > 36
        ? '${firstUserMsg.substring(0, 36)}...'
        : firstUserMsg;

    final session = ChatSession(
      id: _activeSessionId,
      title: title,
      updatedAt: DateTime.now(),
      messages: List<ChatMessage>.from(_messages),
    );

    final idx = _sessions.indexWhere((s) => s.id == _activeSessionId);
    if (idx != -1) {
      _sessions[idx] = session;
    } else {
      _sessions.insert(0, session);
    }
    _sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    try {
      final encoded = jsonEncode(_sessions.take(40).map((s) => s.toJson()).toList());
      await _storage.write(key: _historyKey, value: encoded);
    } catch (_) {}
  }

  void switchSession(String sessionId) {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    _activeSessionId = _sessions[idx].id;
    _messages
      ..clear()
      ..addAll(_sessions[idx].messages);
    notifyListeners();
  }

  Future<void> deleteSession(String sessionId) async {
    _sessions.removeWhere((s) => s.id == sessionId);
    if (_activeSessionId == sessionId) {
      _activeSessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';
      _messages.clear();
    }
    notifyListeners();
    try {
      final encoded = jsonEncode(_sessions.map((s) => s.toJson()).toList());
      await _storage.write(key: _historyKey, value: encoded);
    } catch (_) {}
  }

  Future<void> addWelcomeMessage({String? userId}) async {
    if (_messages.isNotEmpty) return;

    String greetingText =
        'Hello! I am MITRA, your Personal AI Companion. How can I assist you today? You can type or tap the microphone to talk.';

    try {
      final briefing = await _companionService.getDailyBriefing(userId: userId);
      final greeting = briefing['greeting']?.toString();
      final summary = briefing['summary_text']?.toString();
      if (greeting != null && greeting.isNotEmpty) {
        greetingText = summary != null && summary.isNotEmpty ? '$greeting\n\n$summary' : greeting;
      }
      final actions = briefing['quick_actions'] as List<dynamic>?;
      if (actions != null && actions.isNotEmpty) {
        _quickPrompts = actions
            .map((a) => (a is Map ? (a['prompt'] ?? a['label'] ?? '') : a).toString())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}

    if (_messages.isEmpty) {
      _messages.add(
        ChatMessage(
          id: 'welcome_1',
          content: greetingText,
          sender: 'assistant',
          timestamp: DateTime.now(),
          suggestedActions: _quickPrompts,
        ),
      );
      notifyListeners();
    }
  }

  Future<void> sendUserPrompt(String prompt, {String? userId, bool speakResponse = false}) async {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) return;

    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: cleanPrompt,
      sender: 'user',
      timestamp: DateTime.now(),
    );

    final streamingId = 'stream_${DateTime.now().millisecondsSinceEpoch}';
    _messages.add(userMsg);
    _isLoading = true;
    _error = null;
    notifyListeners();
    await _saveCurrentSession();

    bool addedStreamBubble = false;

    try {
      final finalMsg = await _companionService.streamMessage(
        prompt: cleanPrompt,
        userId: userId,
        onDelta: (partial) {
          if (!addedStreamBubble) {
            addedStreamBubble = true;
            _messages.add(
              ChatMessage(
                id: streamingId,
                content: partial,
                sender: 'assistant',
                timestamp: DateTime.now(),
                isStreaming: true,
              ),
            );
          } else {
            final idx = _messages.indexWhere((m) => m.id == streamingId);
            if (idx != -1) {
              _messages[idx] = _messages[idx].copyWith(content: partial, isStreaming: true);
            }
          }
          notifyListeners();
        },
      );

      final idx = _messages.indexWhere((m) => m.id == streamingId);
      if (idx != -1) {
        _messages[idx] = finalMsg.copyWith(isStreaming: false);
      } else {
        _messages.add(finalMsg);
      }

      await _saveCurrentSession();

      if (speakResponse) {
        _voiceService.speak(finalMsg.content);
      }
    } catch (e) {
      _error = e.toString();
      _messages.add(
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: 'Unable to reach MITRA backend. Please check your connection.',
          sender: 'assistant',
          timestamp: DateTime.now(),
        ),
      );
      await _saveCurrentSession();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> handleActionConfirmation(String actionId, bool approved) async {
    final index = _messages.indexWhere((m) => m.pendingAction?.actionId == actionId);
    if (index != -1) {
      final currentAction = _messages[index].pendingAction!;
      _messages[index] = _messages[index].copyWith(
        pendingAction: currentAction.copyWith(status: approved ? 'confirmed' : 'cancelled'),
      );
      notifyListeners();
      await _saveCurrentSession();

      await _companionService.confirmPendingAction(actionId: actionId, approved: approved);
    }
  }

  void clearConversation({String? userId}) {
    _activeSessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';
    _messages.clear();
    notifyListeners();
  }
}
