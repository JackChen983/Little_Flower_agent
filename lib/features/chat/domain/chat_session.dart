/// 聊天会话摘要，供会话切换列表展示。
class ChatSessionSummary {
  const ChatSessionSummary({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.preview,
    required this.messageCount,
  });

  final String id;
  final String title;
  final DateTime updatedAt;
  final String preview;
  final int messageCount;

  ChatSessionSummary copyWith({
    String? id,
    String? title,
    DateTime? updatedAt,
    String? preview,
    int? messageCount,
  }) {
    return ChatSessionSummary(
      id: id ?? this.id,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      preview: preview ?? this.preview,
      messageCount: messageCount ?? this.messageCount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'updatedAt': updatedAt.toIso8601String(),
      'preview': preview,
      'messageCount': messageCount,
    };
  }

  factory ChatSessionSummary.fromJson(Map<String, dynamic> json) {
    return ChatSessionSummary(
      id: json['id'] as String? ?? 'session-default',
      title: json['title'] as String? ?? '新的聊天',
      updatedAt: _dateTimeFromJson(json['updatedAt'] ?? json['updated_at']),
      preview: json['preview'] as String? ?? '',
      messageCount:
          (json['messageCount'] as num?)?.toInt() ??
          (json['message_count'] as num?)?.toInt() ??
          0,
    );
  }
}

DateTime _dateTimeFromJson(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) {
      return parsed;
    }
  }
  return DateTime.now();
}
