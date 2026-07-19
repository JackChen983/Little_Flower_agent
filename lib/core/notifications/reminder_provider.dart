import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'reminder_service.dart';

/// 计划提醒服务提供者，当前使用本地占位实现。
final reminderServiceProvider = Provider<ReminderService>((ref) {
  return LocalReminderService();
});
