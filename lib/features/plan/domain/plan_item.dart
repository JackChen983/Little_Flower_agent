/// 计划执行状态。
enum PlanStatus { pending, done, cancelled }

/// 新建或编辑计划时使用的草稿模型。
class PlanDraft {
  const PlanDraft({
    required this.title,
    this.detail,
    required this.scheduledTime,
    required this.priority,
    required this.notifyEnabled,
  });

  final String title;
  final String? detail;
  final DateTime scheduledTime;
  final int priority;
  final bool notifyEnabled;
}

/// 计划条目模型：用于计划页时间线和聊天计划卡的落地结果。
class PlanItem {
  const PlanItem({
    required this.id,
    required this.title,
    this.detail,
    required this.scheduledTime,
    required this.priority,
    required this.status,
    required this.notifyEnabled,
  });

  final String id;
  final String title;
  final String? detail;
  final DateTime scheduledTime;
  final int priority;
  final PlanStatus status;
  final bool notifyEnabled;

  bool get isDone => status == PlanStatus.done;

  PlanItem copyWith({
    String? id,
    String? title,
    String? detail,
    DateTime? scheduledTime,
    int? priority,
    PlanStatus? status,
    bool? notifyEnabled,
  }) {
    return PlanItem(
      id: id ?? this.id,
      title: title ?? this.title,
      detail: detail ?? this.detail,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      notifyEnabled: notifyEnabled ?? this.notifyEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'detail': detail,
      'scheduledTime': scheduledTime.toIso8601String(),
      'priority': priority,
      'status': status.name,
      'notifyEnabled': notifyEnabled,
    };
  }

  factory PlanItem.fromJson(Map<String, dynamic> json) {
    final rawNotifyEnabled = json['notifyEnabled'] ?? json['notify_enabled'];
    return PlanItem(
      id: json['id'] as String? ?? 'plan-${DateTime.now().microsecondsSinceEpoch}',
      title: json['title'] as String? ?? '未命名计划',
      detail: json['detail'] as String?,
      scheduledTime: _dateTimeFromJson(json['scheduledTime'] ?? json['scheduled_time']),
      priority: (json['priority'] as num?)?.toInt() ?? 2,
      status: _planStatusFromJson(json['status'] as String?),
      notifyEnabled: rawNotifyEnabled is bool ? rawNotifyEnabled : true,
    );
  }
}

PlanStatus _planStatusFromJson(String? value) {
  try {
    return PlanStatus.values.byName(value?.trim().toLowerCase() ?? 'pending');
  } catch (_) {
    return PlanStatus.pending;
  }
}

DateTime _dateTimeFromJson(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) {
      return parsed;
    }
  }
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 19);
}
