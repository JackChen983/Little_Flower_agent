import '../../chat/domain/message.dart';
import '../domain/plan_item.dart';

/// 计划仓储异常：把接口或本地处理失败转成页面可展示的文字。
class PlanRepositoryException implements Exception {
  const PlanRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 计划模块仓储接口：定义日程读取、计划更新和自然语言拆解能力。
abstract class PlanRepository {
  /// 对齐 `GET /api/plan/list?date=YYYY-MM-DD`。
  Future<List<PlanItem>> listTimeline(DateTime date);

  /// 对齐 `POST /api/plan/create`。
  Future<PlanItem> createPlan({
    required PlanDraft draft,
  });

  /// 对齐 `PATCH /api/plan/{id}`，更新完成或取消状态。
  Future<PlanItem> updateStatus({
    required String id,
    required PlanStatus status,
  });

  /// 对齐 `PUT /api/plan/{id}`，更新标题、详情和时间等内容。
  Future<PlanItem> updatePlan({
    required PlanItem item,
  });

  /// 对齐 `PATCH /api/plan/{id}`，切换单条计划的提醒偏好。
  Future<PlanItem> updateNotificationPreference({
    required String id,
    required bool notifyEnabled,
  });

  /// 对齐 `DELETE /api/plan/{id}`。
  Future<void> deletePlan(String id);

  /// 对齐 `POST /api/plan/parse`。
  Future<PlanCardData> parseNaturalLanguage(String input);

  /// 接受聊天中的计划卡，并把它们正式落入计划列表。
  Future<List<PlanItem>> acceptPlanCard(PlanCardData planCard);
}
