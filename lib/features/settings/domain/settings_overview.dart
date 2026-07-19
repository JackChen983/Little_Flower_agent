/// 单个情绪点，用于“我的”页面情绪走势展示。
class MoodPoint {
  const MoodPoint({
    required this.date,
    required this.score,
  });

  final DateTime date;
  final int score;
}

/// 用户侧陪伴配置总表：名字、风格、通知和后端地址都在这里管理。
class CompanionProfile {
  const CompanionProfile({
    required this.companionName,
    required this.userDisplayName,
    required this.themeStyleKey,
    required this.energyLevel,
    required this.sensitivityLevel,
    required this.notificationsEnabled,
    required this.quietHoursEnabled,
    required this.quietHoursStart,
    required this.quietHoursEnd,
    required this.apiBaseUrl,
  });

  final String companionName;
  final String userDisplayName;
  final String themeStyleKey;
  final double energyLevel;
  final double sensitivityLevel;
  final bool notificationsEnabled;
  final bool quietHoursEnabled;
  final String quietHoursStart;
  final String quietHoursEnd;
  final String apiBaseUrl;

  CompanionProfile copyWith({
    String? companionName,
    String? userDisplayName,
    String? themeStyleKey,
    double? energyLevel,
    double? sensitivityLevel,
    bool? notificationsEnabled,
    bool? quietHoursEnabled,
    String? quietHoursStart,
    String? quietHoursEnd,
    String? apiBaseUrl,
  }) {
    return CompanionProfile(
      companionName: companionName ?? this.companionName,
      userDisplayName: userDisplayName ?? this.userDisplayName,
      themeStyleKey: themeStyleKey ?? this.themeStyleKey,
      energyLevel: energyLevel ?? this.energyLevel,
      sensitivityLevel: sensitivityLevel ?? this.sensitivityLevel,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
    );
  }
}

/// 长期记忆条目，会参与画像展示和聊天回复上下文。
class CompanionMemory {
  const CompanionMemory({
    required this.id,
    required this.summary,
    this.source = '长期偏好',
    this.isPinned = false,
    this.useInReply = true,
  });

  final String id;
  final String summary;
  final String source;
  final bool isPinned;
  final bool useInReply;

  CompanionMemory copyWith({
    String? id,
    String? summary,
    String? source,
    bool? isPinned,
    bool? useInReply,
  }) {
    return CompanionMemory(
      id: id ?? this.id,
      summary: summary ?? this.summary,
      source: source ?? this.source,
      isPinned: isPinned ?? this.isPinned,
      useInReply: useInReply ?? this.useInReply,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'summary': summary,
      'source': source,
      'isPinned': isPinned,
      'useInReply': useInReply,
    };
  }

  factory CompanionMemory.fromJson(Map<String, dynamic> json) {
    return CompanionMemory(
      id: json['id'] as String,
      summary: json['summary'] as String,
      source: json['source'] as String? ?? '长期偏好',
      isPinned: json['isPinned'] as bool? ?? false,
      useInReply: json['useInReply'] as bool? ?? true,
    );
  }
}

/// 待保存的记忆草稿，通常来自聊天或日记的自动提炼。
class CompanionMemoryDraft {
  const CompanionMemoryDraft({
    required this.summary,
    required this.source,
  });

  final String summary;
  final String source;
}

/// 记忆保存结果，区分“新建成功”和“命中已有重复项”。
class MemorySaveResult {
  const MemorySaveResult({
    required this.memory,
    required this.created,
  });

  final CompanionMemory memory;
  final bool created;
}

/// 某次提炼动作的统计结果，用于页面提示和后续分析。
class MemoryCaptureResult {
  const MemoryCaptureResult({
    required this.detectedCount,
    required this.createdCount,
  });

  final int detectedCount;
  final int createdCount;
}

/// 设置页聚合视图模型，集中提供页面所需的全部数据块。
class SettingsOverview {
  const SettingsOverview({
    required this.profile,
    required this.moodPoints,
    required this.monthlyRecap,
    required this.memories,
  });

  final CompanionProfile profile;
  final List<MoodPoint> moodPoints;
  final String monthlyRecap;
  final List<CompanionMemory> memories;
}
