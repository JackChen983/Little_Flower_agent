import 'dart:async';
import 'dart:convert';

import '../../../core/storage/app_prefs.dart';
import '../../chat/domain/message.dart';
import '../../../core/constants/app_clock.dart';
import '../domain/plan_item.dart';
import 'plan_repository.dart';

/// 计划模块的本地仓储实现，负责计划列表读写和计划卡接受逻辑。
class MockPlanRepository implements PlanRepository {
  MockPlanRepository() : _items = _loadItems();

  static const _itemsKey = 'plan.items';
  final List<PlanItem> _items;

  /// 启动时优先读取缓存，没有则使用默认演示计划。
  static List<PlanItem> _loadItems() {
    final raw = AppPrefs.instance.getString(_itemsKey);
    if (raw != null && raw.isNotEmpty) {
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => PlanItem.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    return [
      PlanItem(
        id: 'plan-1',
        title: '写周报',
        detail: '把本周重点和风险整理成 3 段。',
        scheduledTime: AppClock.atTime(dayOffset: -1, hour: 10),
        priority: 1,
        status: PlanStatus.done,
        notifyEnabled: false,
      ),
      PlanItem(
        id: 'plan-2',
        title: '健身 40 分钟',
        detail: '只要先开始，不强求完整强度。',
        scheduledTime: AppClock.atTime(dayOffset: -1, hour: 19),
        priority: 2,
        status: PlanStatus.pending,
        notifyEnabled: true,
      ),
      PlanItem(
        id: 'plan-3',
        title: '给妈妈打电话',
        detail: '问问这周家里近况，十分钟也算。',
        scheduledTime: AppClock.atTime(dayOffset: -1, hour: 20, minute: 30),
        priority: 1,
        status: PlanStatus.pending,
        notifyEnabled: true,
      ),
      PlanItem(
        id: 'plan-4',
        title: '周六去还书',
        detail: '顺路把预约单也确认一下。',
        scheduledTime: AppClock.atTime(hour: 15),
        priority: 2,
        status: PlanStatus.pending,
        notifyEnabled: false,
      ),
    ];
  }

  @override
  Future<List<PlanItem>> listTimeline(DateTime date) async {
    final start = DateTime(date.year, date.month, date.day);
    return _items
        .where((item) => !item.scheduledTime.isBefore(start))
        .toList()
      ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
  }

  @override
  Future<PlanItem> createPlan({
    required PlanDraft draft,
  }) async {
    final created = PlanItem(
      id: 'plan-${DateTime.now().microsecondsSinceEpoch}',
      title: draft.title.trim(),
      detail: _normalizeDetail(draft.detail),
      scheduledTime: draft.scheduledTime,
      priority: draft.priority,
      status: PlanStatus.pending,
      notifyEnabled: draft.notifyEnabled,
    );
    _items.add(created);
    _items.sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    _persistItems();
    return created;
  }

  @override
  /// 将一句自然语言粗略拆成计划卡，模拟后端解析结果。
  Future<PlanCardData> parseNaturalLanguage(String input) async {
    final title = input.length > 14 ? '${input.substring(0, 14)}...' : input;
    return PlanCardData(
      title: title.isEmpty ? '今天的小计划' : title,
      subtitle: '先做最轻的第一步，别让计划看起来像命令。',
      tasks: const [
        PlanTask(title: '先确认目标和截止时间', timeLabel: '现在'),
        PlanTask(title: '留出 25 分钟专注处理', timeLabel: '今晚 19:00'),
        PlanTask(title: '结束后回来打个卡', timeLabel: '完成时'),
      ],
    );
  }

  @override
  Future<PlanItem> updateStatus({
    required String id,
    required PlanStatus status,
  }) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Plan not found: $id');
    }

    final updated = _items[index].copyWith(status: status);
    _items[index] = updated;
    _persistItems();
    return updated;
  }

  @override
  Future<PlanItem> updateNotificationPreference({
    required String id,
    required bool notifyEnabled,
  }) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Plan not found: $id');
    }

    final updated = _items[index].copyWith(notifyEnabled: notifyEnabled);
    _items[index] = updated;
    _persistItems();
    return updated;
  }

  @override
  Future<PlanItem> updatePlan({
    required PlanItem item,
  }) async {
    final index = _items.indexWhere((entry) => entry.id == item.id);
    if (index == -1) {
      throw StateError('Plan not found: ${item.id}');
    }

    final updated = item.copyWith(
      title: item.title.trim(),
      detail: _normalizeDetail(item.detail),
    );
    _items[index] = updated;
    _items.sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    _persistItems();
    return updated;
  }

  @override
  Future<void> deletePlan(String id) async {
    _items.removeWhere((item) => item.id == id);
    _persistItems();
  }

  @override
  /// 接受聊天里的计划卡，并按时间标签转换成计划条目。
  Future<List<PlanItem>> acceptPlanCard(PlanCardData planCard) async {
    final base = DateTime(
      AppClock.today.year,
      AppClock.today.month,
      AppClock.today.day,
      19,
    );

    final created = <PlanItem>[];
    for (var i = 0; i < planCard.tasks.length; i++) {
      final task = planCard.tasks[i];
      final scheduledTime = switch (task.timeLabel) {
        '现在' => DateTime(
            AppClock.today.year,
            AppClock.today.month,
            AppClock.today.day,
            18,
            30,
          ),
        '完成时' => DateTime(
            AppClock.today.year,
            AppClock.today.month,
            AppClock.today.day,
            21,
          ),
        _ => base.add(Duration(minutes: i * 45)),
      };

      created.add(
        PlanItem(
          id: 'plan-${_items.length + i + 1}',
          title: task.title,
          scheduledTime: scheduledTime,
          priority: 2,
          status: PlanStatus.pending,
          notifyEnabled: true,
        ),
      );
    }

    _items.addAll(created);
    _items.sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    _persistItems();
    return created;
  }

  void _persistItems() {
    unawaited(
      AppPrefs.instance.setString(
        _itemsKey,
        jsonEncode(_items.map((item) => item.toJson()).toList()),
      ),
    );
  }

  String? _normalizeDetail(String? detail) {
    final normalized = detail?.trim() ?? '';
    return normalized.isEmpty ? null : normalized;
  }
}
