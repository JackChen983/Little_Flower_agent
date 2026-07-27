import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_clock.dart';
import '../../../core/notifications/reminder_provider.dart';
import '../../../core/notifications/reminder_service.dart';
import '../../../core/utils/date_labels.dart';
import '../../chat/domain/message.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/data/settings_repository.dart';
import '../data/api_plan_repository.dart';
import '../data/plan_repository.dart';
import '../domain/plan_item.dart';

/// 计划仓储提供者，优先接真实后端接口。
final planRepositoryProvider = Provider<PlanRepository>((ref) {
  return ApiPlanRepository(
    settingsRepository: ref.read(settingsRepositoryProvider),
  );
});

/// 计划页主控制器，负责日期筛选、创建编辑和提醒同步。
final planControllerProvider = NotifierProvider<PlanController, PlanState>(
  PlanController.new,
);

/// 计划页状态：当前选中日期和时间线列表。
class PlanState {
  const PlanState({
    required this.date,
    required this.items,
    required this.isLoading,
  });

  final DateTime date;
  final List<PlanItem> items;
  final bool isLoading;

  List<PlanItem> get todayItems {
    return items.where((item) => isSameDay(item.scheduledTime, date)).toList();
  }

  List<PlanItem> get upcomingItems {
    return items.where((item) => !isSameDay(item.scheduledTime, date)).toList();
  }

  PlanState copyWith({DateTime? date, List<PlanItem>? items, bool? isLoading}) {
    return PlanState(
      date: date ?? this.date,
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class PlanController extends Notifier<PlanState> {
  late final PlanRepository _repository;
  late final ReminderService _reminderService;
  late final SettingsRepository _settingsRepository;

  @override
  /// 初始化今天的计划列表，并同步提醒状态。
  PlanState build() {
    _repository = ref.read(planRepositoryProvider);
    _reminderService = ref.read(reminderServiceProvider);
    _settingsRepository = ref.read(settingsRepositoryProvider);
    final today = AppClock.today;
    final nextState = PlanState(date: today, items: const [], isLoading: true);
    unawaited(_bootstrap(today));
    return nextState;
  }

  /// 切换计划完成状态，并刷新提醒配置。
  Future<void> togglePlan(String id) async {
    final current = state.items.firstWhere((item) => item.id == id);
    final nextStatus = current.isDone ? PlanStatus.pending : PlanStatus.done;
    final updated = await _repository.updateStatus(id: id, status: nextStatus);
    final nextItems = [
      for (final item in state.items)
        if (item.id == id) updated else item,
    ];
    state = state.copyWith(items: nextItems, isLoading: false);
    await _syncReminders(items: nextItems);
  }

  /// 新建计划后重新读取时间线，保持排序一致。
  Future<void> createPlan(PlanDraft draft) async {
    final created = await _repository.createPlan(draft: draft);
    final nextItems = _upsertItem(state.items, created);
    state = state.copyWith(items: nextItems, isLoading: false);
    await _syncReminders(items: state.items);
  }

  Future<void> updatePlan(PlanItem item) async {
    final updated = await _repository.updatePlan(item: item);
    final nextItems = _replaceTimelineItem(state.items, updated);
    state = state.copyWith(items: nextItems, isLoading: false);
    await _syncReminders(items: state.items);
  }

  Future<void> deletePlan(String id) async {
    await _repository.deletePlan(id);
    final nextItems = state.items.where((item) => item.id != id).toList();
    state = state.copyWith(items: nextItems, isLoading: false);
    await _syncReminders(items: state.items);
  }

  void selectDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    state = state.copyWith(date: normalized);
    unawaited(_reloadTimelineSafely(normalized));
  }

  /// 接受聊天中产出的计划卡，将其正式落成计划条目。
  Future<void> acceptPlanCard(PlanCardData planCard) async {
    final created = await _repository.acceptPlanCard(planCard);
    var nextItems = state.items;
    for (final item in created) {
      nextItems = _upsertItem(nextItems, item);
    }
    state = state.copyWith(items: nextItems, isLoading: false);
    await _syncReminders(items: state.items);
  }

  Future<void> toggleReminder(String id) async {
    final current = state.items.firstWhere((item) => item.id == id);
    final updated = await _repository.updateNotificationPreference(
      id: id,
      notifyEnabled: !current.notifyEnabled,
    );
    final nextItems = [
      for (final item in state.items)
        if (item.id == id) updated else item,
    ];
    state = state.copyWith(items: nextItems, isLoading: false);
    await _syncReminders(items: nextItems);
  }

  Future<void> refreshRemindersFromSettings() async {
    await _syncReminders(items: state.items);
  }

  /// 把计划列表和用户通知设置一起交给提醒服务同步。
  Future<void> _syncReminders({List<PlanItem>? items}) async {
    final profile = await _settingsRepository.loadProfile();
    await _reminderService.syncPlanReminders(
      items: items ?? await _repository.listTimeline(AppClock.today),
      notificationsEnabled: profile.notificationsEnabled,
      quietHoursEnabled: profile.quietHoursEnabled,
      quietHoursStart: profile.quietHoursStart,
      quietHoursEnd: profile.quietHoursEnd,
    );
  }

  Future<void> _reloadTimeline(DateTime date) async {
    final items = await _repository.listTimeline(date);
    state = state.copyWith(
      date: DateTime(date.year, date.month, date.day),
      items: items,
      isLoading: false,
    );
  }

  Future<void> _reloadTimelineSafely(DateTime date) async {
    state = state.copyWith(
      date: DateTime(date.year, date.month, date.day),
      isLoading: true,
    );
    try {
      await _reloadTimeline(date);
    } catch (_) {
      state = state.copyWith(isLoading: false);
      // 被动刷新失败时先静默保留当前状态，显式提交动作由页面层提示错误。
    }
  }

  Future<void> _syncRemindersSafely() async {
    try {
      await _syncReminders(items: state.items);
    } catch (_) {
      // 初始化提醒失败不阻塞页面主流程。
    }
  }

  Future<void> _bootstrap(DateTime date) async {
    await _reloadTimelineSafely(date);
    await _syncRemindersSafely();
  }

  List<PlanItem> _upsertItem(List<PlanItem> items, PlanItem nextItem) {
    final next = [
      for (final item in items)
        if (item.id == nextItem.id) nextItem else item,
    ];
    if (!next.any((item) => item.id == nextItem.id)) {
      next.add(nextItem);
    }
    next.sort(
      (left, right) => left.scheduledTime.compareTo(right.scheduledTime),
    );
    return next;
  }

  List<PlanItem> _replaceTimelineItem(List<PlanItem> items, PlanItem nextItem) {
    final currentDate = state.date;
    final visibleOnCurrentTimeline = !nextItem.scheduledTime.isBefore(
      currentDate,
    );
    final next = <PlanItem>[];
    for (final item in items) {
      if (item.id != nextItem.id) {
        next.add(item);
        continue;
      }
      if (visibleOnCurrentTimeline) {
        next.add(nextItem);
      }
    }
    if (visibleOnCurrentTimeline &&
        !next.any((item) => item.id == nextItem.id)) {
      next.add(nextItem);
    }
    next.sort(
      (left, right) => left.scheduledTime.compareTo(right.scheduledTime),
    );
    return next;
  }
}
