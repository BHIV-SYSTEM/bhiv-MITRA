import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../core/auth_storage.dart';
import '../core/constants.dart';
import '../models/chat_message.dart';
import 'auth_service.dart';

class CompanionService {
  final ApiClient _apiClient;
  final AuthStorage _authStorage;
  final AuthService _authService;

  CompanionService({ApiClient? apiClient, AuthStorage? authStorage, AuthService? authService})
      : _apiClient = apiClient ?? ApiClient(),
        _authStorage = authStorage ?? AuthStorage(),
        _authService = authService ?? AuthService();

  Future<String> _resolveUserId([String? explicitUserId]) async {
    final token = await _authStorage.getToken();
    if (token == null || token.isEmpty) {
      final session = await _authService.continueAsGuest();
      return session.userId;
    }
    if (explicitUserId != null && explicitUserId.isNotEmpty) return explicitUserId;
    return await _authStorage.getUserId() ?? 'guest_user';
  }

  /// Send user message to MITRA Companion (matches web frontend CompanionService.chat)
  Future<ChatMessage> sendMessage({
    required String prompt,
    String? userId,
    String? sessionId,
  }) async {
    final resolvedUserId = await _resolveUserId(userId);
    final payload = {
      'user_id': resolvedUserId,
      'message': prompt,
      'platform': 'web',
    };

    final response = await _apiClient.post(
      MitraConstants.chatEndpoint,
      body: payload,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));

      PendingActionInfo? action;
      if (data['pending_action'] is Map<String, dynamic>) {
        action = PendingActionInfo.fromJson(data['pending_action']);
      } else if (data['capability_result'] is Map<String, dynamic>) {
        final cap = data['capability_result'] as Map<String, dynamic>;
        if (cap['pending_action_id'] != null) {
          action = PendingActionInfo.fromJson(cap);
        } else if (cap['confirmation'] is Map<String, dynamic>) {
          action = PendingActionInfo.fromJson(cap['confirmation']);
        } else if (cap['data'] is Map<String, dynamic> &&
            (cap['data'] as Map<String, dynamic>)['pending_action_id'] != null) {
          action = PendingActionInfo.fromJson(cap['data']);
        }
      }

      final text = (data['message'] ?? data['reply'] ?? data['response'] ?? data['content'] ?? '').toString();
      final suggested = (data['suggested_actions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [];

      return ChatMessage(
        id: data['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
        content: text.isNotEmpty ? text : 'I processed your request.',
        sender: 'assistant',
        timestamp: DateTime.now(),
        metadata: data['capability_result'] as Map<String, dynamic>?,
        pendingAction: action,
        suggestedActions: suggested,
      );
    } else {
      final errBody = jsonDecode(utf8.decode(response.bodyBytes));
      throw ApiException(
        statusCode: response.statusCode,
        message: errBody['detail']?.toString() ?? errBody['error']?.toString() ?? 'Server error',
      );
    }
  }

  /// High-Speed SSE Streaming Chat (matches web CompanionService.chatStream)
  Future<ChatMessage> streamMessage({
    required String prompt,
    required void Function(String partialText) onDelta,
    String? userId,
  }) async {
    final resolvedUserId = await _resolveUserId(userId);
    final token = await _authStorage.getToken();
    final url = Uri.parse('${MitraConstants.baseApiUrl}${MitraConstants.chatStreamEndpoint}');

    final request = http.Request('POST', url)
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'text/event-stream'
      ..body = jsonEncode({
        'user_id': resolvedUserId,
        'message': prompt,
        'platform': 'web',
      });

    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    final client = http.Client();
    try {
      final streamedResponse = await client.send(request).timeout(const Duration(seconds: 45));
      if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
        client.close();
        return await sendMessage(prompt: prompt, userId: resolvedUserId);
      }

      var accumulated = '';
      PendingActionInfo? pendingAction;
      Map<String, dynamic>? metadata;
      List<String> suggested = const [];

      final lines = streamedResponse.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final rawLine in lines) {
        final line = rawLine.trimRight();
        if (!line.startsWith('data:')) continue;
        var dataContent = line.substring(5);
        if (dataContent.startsWith(' ')) dataContent = dataContent.substring(1);

        if (dataContent == '[DONE]') break;
        if (dataContent.startsWith('Error:')) {
          throw ApiException(statusCode: 500, message: dataContent.substring(6).trim());
        }

        if (dataContent.startsWith('{') && dataContent.endsWith('}')) {
          try {
            final parsed = jsonDecode(dataContent);
            if (parsed is Map<String, dynamic>) {
              final type = parsed['type']?.toString();
              if (type == 'assistant_delta' && parsed['delta'] != null) {
                accumulated += parsed['delta'].toString();
                onDelta(accumulated);
                continue;
              }
              if (type == 'message_complete') {
                if (parsed['message'] is String && (parsed['message'] as String).isNotEmpty) {
                  accumulated = parsed['message'] as String;
                  onDelta(accumulated);
                }
                if (parsed['capability_result'] is Map<String, dynamic>) {
                  metadata = parsed['capability_result'] as Map<String, dynamic>;
                  if (metadata['pending_action_id'] != null) {
                    pendingAction = PendingActionInfo.fromJson(metadata);
                  } else if (metadata['confirmation'] is Map<String, dynamic>) {
                    pendingAction = PendingActionInfo.fromJson(metadata['confirmation']);
                  }
                }
                if (parsed['pending_action'] is Map<String, dynamic>) {
                  pendingAction = PendingActionInfo.fromJson(parsed['pending_action']);
                }
                if (parsed['suggested_actions'] is List) {
                  suggested = (parsed['suggested_actions'] as List).map((e) => e.toString()).toList();
                }
                break;
              }
              if (type == 'error') {
                throw ApiException(statusCode: 500, message: parsed['error']?.toString() ?? 'Stream error');
              }
              continue;
            }
          } catch (e) {
            if (e is ApiException) rethrow;
          }
        }

        accumulated += dataContent;
        onDelta(accumulated);
      }

      if (accumulated.trim().isEmpty) {
        return await sendMessage(prompt: prompt, userId: resolvedUserId);
      }

      return ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        content: accumulated,
        sender: 'assistant',
        timestamp: DateTime.now(),
        metadata: metadata,
        pendingAction: pendingAction,
        suggestedActions: suggested,
      );
    } catch (_) {
      // Smooth fallback to standard REST chat if stream drops
      return await sendMessage(prompt: prompt, userId: resolvedUserId);
    } finally {
      client.close();
    }
  }

  /// Confirm or Cancel pending communication actions (WhatsApp / Email)
  Future<bool> confirmPendingAction({
    required String actionId,
    required bool approved,
  }) async {
    final endpoint =
        '${MitraConstants.communicationActionEndpoint}/${Uri.encodeComponent(actionId)}/${approved ? "confirm" : "cancel"}';
    final response = await _apiClient.post(endpoint, body: {});
    return response.statusCode >= 200 && response.statusCode < 300;
  }

  /// Daily Briefing
  Future<Map<String, dynamic>> getDailyBriefing({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get('${MitraConstants.briefingEndpoint}/${Uri.encodeComponent(uid)}');
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return jsonDecode(utf8.decode(resp.bodyBytes));
    }
    throw ApiException(statusCode: resp.statusCode, message: 'Failed to load briefing');
  }

  /// Tasks
  Future<List<dynamic>> getTasks({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get('${MitraConstants.tasksEndpoint}/list', queryParams: {'user_id': uid});
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      return (data['tasks'] as List<dynamic>?) ?? [];
    }
    throw ApiException(statusCode: resp.statusCode, message: 'Failed to load tasks');
  }

  Future<void> createTask(String title, {String priority = 'medium', String category = 'general', String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.post(
      '${MitraConstants.tasksEndpoint}/create?user_id=${Uri.encodeComponent(uid)}',
      body: {'title': title, 'priority': priority, 'category': category},
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw ApiException(statusCode: resp.statusCode, message: 'Failed to create task');
    }
  }

  Future<void> updateTaskStatus(String taskId, String status, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.post(
      '${MitraConstants.tasksEndpoint}/update?task_id=${Uri.encodeComponent(taskId)}&status=${Uri.encodeComponent(status)}&user_id=${Uri.encodeComponent(uid)}',
      body: {},
    );
  }

  Future<void> deleteTask(String taskId, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.delete('${MitraConstants.tasksEndpoint}/${Uri.encodeComponent(taskId)}', queryParams: {'user_id': uid});
  }

  /// Calendar
  Future<List<dynamic>> getCalendarEvents({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get(MitraConstants.calendarEndpoint, queryParams: {'user_id': uid});
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      return (data['events'] as List<dynamic>?) ?? [];
    }
    throw ApiException(statusCode: resp.statusCode, message: 'Failed to load events');
  }

  Future<void> createCalendarEvent({
    required String title,
    required String start,
    String? end,
    String location = '',
    String description = '',
    String? userId,
  }) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.post(
      '${MitraConstants.calendarEndpoint}?user_id=${Uri.encodeComponent(uid)}',
      body: {
        'title': title,
        'start': start,
        if (end != null) 'end': end,
        'location': location,
        'description': description,
        'color': '#7c5cfc',
        'timezone': 'Asia/Kolkata',
      },
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw ApiException(statusCode: resp.statusCode, message: 'Failed to create event');
    }
  }

  Future<void> deleteCalendarEvent(String eventId, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.delete('${MitraConstants.calendarEndpoint}/${Uri.encodeComponent(eventId)}', queryParams: {'user_id': uid});
  }

  /// Reminders
  Future<List<dynamic>> getReminders({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get('${MitraConstants.remindersEndpoint}/list', queryParams: {'user_id': uid});
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      return (data['reminders'] as List<dynamic>?) ?? [];
    }
    throw ApiException(statusCode: resp.statusCode, message: 'Failed to load reminders');
  }

  Future<void> createReminder(String message, String time, {String? repeat, String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.post(
      '${MitraConstants.remindersEndpoint}/create?user_id=${Uri.encodeComponent(uid)}',
      body: {'message': message, 'time': time, if (repeat != null) 'repeat': repeat},
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw ApiException(statusCode: resp.statusCode, message: 'Failed to create reminder');
    }
  }

  Future<void> deleteReminder(String reminderId, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.delete('${MitraConstants.remindersEndpoint}/${Uri.encodeComponent(reminderId)}', queryParams: {'user_id': uid});
  }

  /// Knowledge / Memory
  Future<Map<String, dynamic>> getMemory({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get('${MitraConstants.memoryEndpoint}/${Uri.encodeComponent(uid)}');
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      return (data['facts'] as Map<String, dynamic>?) ?? {};
    }
    throw ApiException(statusCode: resp.statusCode, message: 'Failed to load knowledge');
  }

  Future<void> setMemoryFact(String key, String value, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.post(
      '${MitraConstants.memoryEndpoint}/${Uri.encodeComponent(uid)}',
      body: {'key': key, 'value': value, 'source': 'user'},
    );
  }

  Future<void> deleteMemoryFact(String key, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.delete('${MitraConstants.memoryEndpoint}/${Uri.encodeComponent(uid)}/${Uri.encodeComponent(key)}');
  }

  /// Analytics & Habits
  Future<Map<String, dynamic>> getAnalytics({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get('${MitraConstants.analyticsEndpoint}/${Uri.encodeComponent(uid)}');
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return jsonDecode(utf8.decode(resp.bodyBytes));
    }
    return {
      'completion_rate': 0,
      'productivity_score': 0,
      'peak_focus_window': '9:00 AM – 11:30 AM',
      'total_tasks': 0,
      'completed_tasks': 0,
      'insights': [],
    };
  }

  Future<List<dynamic>> getHabits({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get('${MitraConstants.habitsEndpoint}/list', queryParams: {'user_id': uid});
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      return (data['habits'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<void> createHabit(String name, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.post('${MitraConstants.habitsEndpoint}/create?user_id=${Uri.encodeComponent(uid)}', body: {'name': name});
  }

  Future<void> toggleHabit(String habitId, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.post(
      '${MitraConstants.habitsEndpoint}/toggle?user_id=${Uri.encodeComponent(uid)}&habit_id=${Uri.encodeComponent(habitId)}',
      body: {},
    );
  }

  Future<void> deleteHabit(String habitId, {String? userId}) async {
    final uid = await _resolveUserId(userId);
    await _apiClient.delete('${MitraConstants.habitsEndpoint}/${Uri.encodeComponent(habitId)}', queryParams: {'user_id': uid});
  }

  /// Workflows
  Future<List<dynamic>> getWorkflows({String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.get(MitraConstants.workflowsEndpoint, queryParams: {'user_id': uid});
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      return (data['workflows'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<Map<String, dynamic>> runWorkflow(String workflowName, {String? message, String? userId}) async {
    final uid = await _resolveUserId(userId);
    final resp = await _apiClient.post(
      MitraConstants.workflowRunEndpoint,
      body: {'workflow_name': workflowName, 'user_id': uid, if (message != null) 'message': message},
    );
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return jsonDecode(utf8.decode(resp.bodyBytes));
    }
    throw ApiException(statusCode: resp.statusCode, message: 'Workflow execution failed');
  }
}
