import '../../features/plan/domain/plan_item.dart';

/// 计划提醒接口：后续可替换成平台通知或后端推送实现。
abstract class ReminderService {
  Future<void> syncPlanReminders({
    required List<PlanItem> items,
    required bool notificationsEnabled,
    required bool quietHoursEnabled,
    required String quietHoursStart,
    required String quietHoursEnd,
  });
}

/// 本地占位实现，先保留提醒同步的数据流和调用时机。
class LocalReminderService implements ReminderService {
  @override
  Future<void> syncPlanReminders({
    required List<PlanItem> items,
    required bool notificationsEnabled,
    required bool quietHoursEnabled,
    required String quietHoursStart,
    required String quietHoursEnd,
  }) async {
    // 真实通知能力后续再接平台层，这里先保留同步入口。
  }
}
