/// 聊天双方角色。
enum MessageRole { user, assistant }

/// 消息业务类型，决定不同的展示和联动行为。
enum MessageType { chat, diary, planCard, feedback }

/// 消息发送状态，用于驱动逐字流式更新效果。
enum MessageStatus { sending, streaming, done, failed }

/// 聊天消息模型，统一承载文本、计划卡、状态和时间等信息。
class Message {
  const Message({
    required this.id,
    required this.role,
    required this.content,
    required this.time,
    required this.type,
    required this.status,
    this.planCard,
  });

  final String id;
  final MessageRole role;
  final String content;
  final DateTime time;
  final MessageType type;
  final MessageStatus status;
  final PlanCardData? planCard;

  bool get isUser => role == MessageRole.user;

  Message copyWith({
    String? id,
    MessageRole? role,
    String? content,
    DateTime? time,
    MessageType? type,
    MessageStatus? status,
    PlanCardData? planCard,
  }) {
    return Message(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      time: time ?? this.time,
      type: type ?? this.type,
      status: status ?? this.status,
      planCard: planCard ?? this.planCard,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'role': role.name,
      'content': content,
      'time': time.toIso8601String(),
      'type': type.name,
      'status': status.name,
      'planCard': planCard?.toJson(),
    };
  }

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String,
      role: MessageRole.values.byName(json['role'] as String),
      content: json['content'] as String,
      time: DateTime.parse(json['time'] as String),
      type: MessageType.values.byName(json['type'] as String),
      status: MessageStatus.values.byName(json['status'] as String),
      planCard: json['planCard'] == null
          ? null
          : PlanCardData.fromJson(Map<String, dynamic>.from(json['planCard'] as Map)),
    );
  }
}

/// 聊天中的计划卡数据，用于先预览再确认落入计划模块。
class PlanCardData {
  const PlanCardData({
    required this.title,
    required this.subtitle,
    required this.tasks,
    this.accepted = false,
  });

  final String title;
  final String subtitle;
  final List<PlanTask> tasks;
  final bool accepted;

  PlanCardData copyWith({
    String? title,
    String? subtitle,
    List<PlanTask>? tasks,
    bool? accepted,
  }) {
    return PlanCardData(
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      tasks: tasks ?? this.tasks,
      accepted: accepted ?? this.accepted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'subtitle': subtitle,
      'accepted': accepted,
      'tasks': tasks.map((task) => task.toJson()).toList(),
    };
  }

  factory PlanCardData.fromJson(Map<String, dynamic> json) {
    return PlanCardData(
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      accepted: json['accepted'] as bool? ?? false,
      tasks: (json['tasks'] as List<dynamic>)
          .map((task) => PlanTask.fromJson(Map<String, dynamic>.from(task as Map)))
          .toList(),
    );
  }
}

/// 计划卡里的单个任务项。
class PlanTask {
  const PlanTask({
    required this.title,
    required this.timeLabel,
    this.done = false,
  });

  final String title;
  final String timeLabel;
  final bool done;

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'timeLabel': timeLabel,
      'done': done,
    };
  }

  factory PlanTask.fromJson(Map<String, dynamic> json) {
    return PlanTask(
      title: json['title'] as String,
      timeLabel: json['timeLabel'] as String,
      done: json['done'] as bool? ?? false,
    );
  }
}
