class ChatMessage {
  final String id;
  final String content;
  final String sender; // 'user' | 'assistant' | 'system'
  final DateTime timestamp;
  final Map<String, dynamic>? metadata;
  final PendingActionInfo? pendingAction;
  final List<String> suggestedActions;
  final bool isStreaming;

  ChatMessage({
    required this.id,
    required this.content,
    required this.sender,
    required this.timestamp,
    this.metadata,
    this.pendingAction,
    this.suggestedActions = const [],
    this.isStreaming = false,
  });

  bool get isUser => sender == 'user';
  bool get isAssistant => sender == 'assistant';

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      content: json['message'] ?? json['content'] ?? json['text'] ?? json['reply'] ?? '',
      sender: json['sender'] ?? (json['role'] == 'user' ? 'user' : 'assistant'),
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp']) ?? DateTime.now()
          : DateTime.now(),
      metadata: json['metadata'] as Map<String, dynamic>?,
      pendingAction: json['pending_action'] != null
          ? PendingActionInfo.fromJson(json['pending_action'])
          : null,
      suggestedActions: (json['suggested_actions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'content': content,
      'sender': sender,
      'timestamp': timestamp.toIso8601String(),
      'metadata': metadata,
      'pending_action': pendingAction?.toJson(),
      'suggested_actions': suggestedActions,
    };
  }

  ChatMessage copyWith({
    String? content,
    Map<String, dynamic>? metadata,
    PendingActionInfo? pendingAction,
    List<String>? suggestedActions,
    bool? isStreaming,
  }) {
    return ChatMessage(
      id: id,
      content: content ?? this.content,
      sender: sender,
      timestamp: timestamp,
      metadata: metadata ?? this.metadata,
      pendingAction: pendingAction ?? this.pendingAction,
      suggestedActions: suggestedActions ?? this.suggestedActions,
      isStreaming: isStreaming ?? this.isStreaming,
    );
  }
}

class PendingActionInfo {
  final String actionId;
  final String channel; // 'whatsapp' | 'email' | 'calendar'
  final String recipient;
  final String previewText;
  final String status; // 'pending' | 'confirmed' | 'cancelled'

  PendingActionInfo({
    required this.actionId,
    required this.channel,
    required this.recipient,
    required this.previewText,
    this.status = 'pending',
  });

  factory PendingActionInfo.fromJson(Map<String, dynamic> json) {
    return PendingActionInfo(
      actionId: json['pending_action_id']?.toString() ??
          json['action_id']?.toString() ??
          json['id']?.toString() ??
          '',
      channel: json['channel']?.toString() ?? 'whatsapp',
      recipient: json['recipient']?.toString() ?? json['to']?.toString() ?? '',
      previewText: json['content']?.toString() ??
          json['preview_text']?.toString() ??
          json['body']?.toString() ??
          json['message']?.toString() ??
          '',
      status: json['status']?.toString() ?? 'pending',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'action_id': actionId,
      'channel': channel,
      'recipient': recipient,
      'preview_text': previewText,
      'status': status,
    };
  }

  PendingActionInfo copyWith({String? status}) {
    return PendingActionInfo(
      actionId: actionId,
      channel: channel,
      recipient: recipient,
      previewText: previewText,
      status: status ?? this.status,
    );
  }
}

class ChatSession {
  final String id;
  final String title;
  final DateTime updatedAt;
  final List<ChatMessage> messages;

  ChatSession({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
  });

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] as List<dynamic>?) ?? [];
    return ChatSession(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title']?.toString() ?? 'New chat',
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      messages: rawMsgs
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'updatedAt': updatedAt.toIso8601String(),
      'messages': messages.map((m) => m.toJson()).toList(),
    };
  }

  ChatSession copyWith({
    String? title,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
  }) {
    return ChatSession(
      id: id,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
    );
  }
}
