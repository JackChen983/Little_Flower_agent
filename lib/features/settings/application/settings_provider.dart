import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_demo_data_service.dart';
import '../data/mock_settings_repository.dart';
import '../data/settings_repository.dart';
import '../domain/settings_overview.dart';

/// 设置仓储提供者，统一屏蔽具体数据来源。
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return MockSettingsRepository();
});

/// 设置页主状态控制器，负责资料、记忆、统计和本地重置等操作。
final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, SettingsOverview>(
      SettingsController.new,
    );

/// 方便主题和全局 UI 直接订阅当前陪伴配置。
final companionProfileProvider = Provider<CompanionProfile?>((ref) {
  return ref.watch(settingsControllerProvider).valueOrNull?.profile;
});

class SettingsController extends AsyncNotifier<SettingsOverview> {
  late final SettingsRepository _repository;
  late final LocalDemoDataService _localDemoDataService;

  @override
  /// 首次构建时并行准备设置总览需要的全部本地数据。
  Future<SettingsOverview> build() async {
    _repository = ref.read(settingsRepositoryProvider);
    _localDemoDataService = ref.read(localDemoDataServiceProvider);
    return _loadOverview();
  }

  /// 保存陪伴配置，先乐观更新界面，再落本地存储。
  Future<void> saveProfile(CompanionProfile profile) async {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }

    state = AsyncData(
      SettingsOverview(
        profile: profile,
        moodPoints: current.moodPoints,
        monthlyRecap: current.monthlyRecap,
        memories: current.memories,
      ),
    );

    await _repository.saveProfile(profile);
  }

  /// 删除单条记忆，并同步刷新设置页展示。
  Future<void> deleteMemory(String id) async {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }

    final nextMemories = current.memories
        .where((memory) => memory.id != id)
        .toList();

    state = AsyncData(
      SettingsOverview(
        profile: current.profile,
        moodPoints: current.moodPoints,
        monthlyRecap: current.monthlyRecap,
        memories: nextMemories,
      ),
    );

    await _repository.deleteMemory(id);
  }

  /// 更新记忆条目，比如置顶和是否参与回复。
  Future<void> updateMemory(CompanionMemory memory) async {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }

    final nextMemories = [
      for (final item in current.memories)
        if (item.id == memory.id) memory else item,
    ];

    state = AsyncData(
      SettingsOverview(
        profile: current.profile,
        moodPoints: current.moodPoints,
        monthlyRecap: current.monthlyRecap,
        memories: nextMemories,
      ),
    );

    await _repository.updateMemory(memory);
  }

  /// 手动新增记忆，供“我的”页面直接补充长期偏好。
  Future<MemorySaveResult?> createMemory({
    required String summary,
    String source = '手动添加',
  }) async {
    final current = state.valueOrNull;
    if (current == null) {
      return null;
    }

    final result = await _repository.saveMemoryDraft(
      CompanionMemoryDraft(
        summary: summary,
        source: source,
      ),
    );

    if (result.created) {
      state = AsyncData(
        SettingsOverview(
          profile: current.profile,
          moodPoints: current.moodPoints,
          monthlyRecap: current.monthlyRecap,
          memories: [result.memory, ...current.memories],
        ),
      );
    }

    return result;
  }

  /// 恢复默认陪伴配置，不清理聊天、日记和计划数据。
  Future<void> restoreDefaultProfile() async {
    await _repository.resetProfile();
    state = AsyncData(await _loadOverview());
  }

  /// 清空长期记忆，但保留其他设置内容。
  Future<void> clearAllMemories() async {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }

    state = AsyncData(
      SettingsOverview(
        profile: current.profile,
        moodPoints: current.moodPoints,
        monthlyRecap: current.monthlyRecap,
        memories: const [],
      ),
    );

    await _repository.clearMemories();
  }

  /// 重置整个前端演示数据，便于重新预览初始效果。
  Future<void> resetDemoData() async {
    await _localDemoDataService.resetAll();
    state = AsyncData(await _loadOverview());
  }

  /// 组装设置页所需的资料、记忆和统计等聚合数据。
  Future<SettingsOverview> _loadOverview() async {
    final profile = await _repository.loadProfile();
    final moodPoints = _repository.loadMoodStats();
    final memories = _repository.loadMemories();

    return SettingsOverview(
      profile: profile,
      moodPoints: moodPoints,
      monthlyRecap: '这个月你扛过了几次密集输出，也慢慢学会在忙完以后给自己一点缓冲。',
      memories: memories,
    );
  }
}
