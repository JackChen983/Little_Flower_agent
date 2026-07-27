import 'dart:convert';

import '../../../core/constants/app_clock.dart';
import '../../../core/network/backend_base_url.dart';
import '../../../core/storage/app_prefs.dart';
import '../domain/settings_overview.dart';
import 'settings_repository.dart';

/// 设置模块的本地仓储实现，所有数据都落在 SharedPreferences。
class MockSettingsRepository implements SettingsRepository {
  static const _companionNameKey = 'settings.companion_name';
  static const _userDisplayNameKey = 'settings.user_display_name';
  static const _themeStyleKey = 'settings.theme_style';
  static const _energyLevelKey = 'settings.energy_level';
  static const _sensitivityLevelKey = 'settings.sensitivity_level';
  static const _notificationsEnabledKey = 'settings.notifications_enabled';
  static const _quietHoursEnabledKey = 'settings.quiet_hours_enabled';
  static const _quietHoursStartKey = 'settings.quiet_hours_start';
  static const _quietHoursEndKey = 'settings.quiet_hours_end';
  static const _apiBaseUrlKey = 'settings.api_base_url';
  static const _memoriesKey = 'settings.memories';

  @override
  /// 读取陪伴人设、通知偏好和后端地址等配置。
  Future<CompanionProfile> loadProfile() async {
    final prefs = AppPrefs.instance;
    final storedApiBaseUrl = prefs.getString(_apiBaseUrlKey);
    final apiBaseUrl =
        storedApiBaseUrl == null ||
            storedApiBaseUrl.trim().isEmpty ||
            storedApiBaseUrl == 'http://192.168.1.19:8000'
        ? kBackendExampleUrl
        : normalizeBackendBaseUrl(storedApiBaseUrl) ?? storedApiBaseUrl;
    return CompanionProfile(
      companionName: prefs.getString(_companionNameKey) ?? '晚风',
      userDisplayName: prefs.getString(_userDisplayNameKey) ?? '你',
      themeStyleKey: prefs.getString(_themeStyleKey) ?? 'warm',
      energyLevel: prefs.getDouble(_energyLevelKey) ?? 0.35,
      sensitivityLevel: prefs.getDouble(_sensitivityLevelKey) ?? 0.7,
      notificationsEnabled: prefs.getBool(_notificationsEnabledKey) ?? true,
      quietHoursEnabled: prefs.getBool(_quietHoursEnabledKey) ?? true,
      quietHoursStart: prefs.getString(_quietHoursStartKey) ?? '23:30',
      quietHoursEnd: prefs.getString(_quietHoursEndKey) ?? '08:00',
      apiBaseUrl: apiBaseUrl,
    );
  }

  @override
  /// 更新设置页编辑后的配置，并同步写入本地缓存。
  Future<void> saveProfile(CompanionProfile profile) async {
    final prefs = AppPrefs.instance;
    await prefs.setString(_companionNameKey, profile.companionName);
    await prefs.setString(_userDisplayNameKey, profile.userDisplayName);
    await prefs.setString(_themeStyleKey, profile.themeStyleKey);
    await prefs.setDouble(_energyLevelKey, profile.energyLevel);
    await prefs.setDouble(_sensitivityLevelKey, profile.sensitivityLevel);
    await prefs.setBool(_notificationsEnabledKey, profile.notificationsEnabled);
    await prefs.setBool(_quietHoursEnabledKey, profile.quietHoursEnabled);
    await prefs.setString(_quietHoursStartKey, profile.quietHoursStart);
    await prefs.setString(_quietHoursEndKey, profile.quietHoursEnd);
    await prefs.setString(
      _apiBaseUrlKey,
      normalizeBackendBaseUrl(profile.apiBaseUrl) ?? profile.apiBaseUrl,
    );
  }

  @override
  /// 读取长期记忆列表，没有数据时回填默认演示样例。
  List<CompanionMemory> loadMemories() {
    final raw = AppPrefs.instance.getString(_memoriesKey);
    if (raw != null && raw.isNotEmpty) {
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => CompanionMemory.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    final defaults = const [
      CompanionMemory(
        id: 'memory-1',
        summary: '你最近常在周五晚感到精疲力尽。',
        source: '聊天观察',
      ),
      CompanionMemory(
        id: 'memory-2',
        summary: '你更喜欢被温柔提醒，而不是被催促。',
        source: '互动偏好',
      ),
      CompanionMemory(
        id: 'memory-3',
        summary: '你把和家人的联系看得很重。',
        source: '长期记忆',
      ),
    ];
    _persistMemories(defaults);
    return defaults;
  }

  @override
  /// 保存一条记忆草稿，保存前会先做简单去重。
  Future<MemorySaveResult> saveMemoryDraft(CompanionMemoryDraft draft) async {
    final current = loadMemories();
    final normalizedDraft = _normalizeMemory(draft.summary);
    for (final memory in current) {
      if (_normalizeMemory(memory.summary) == normalizedDraft) {
        return MemorySaveResult(memory: memory, created: false);
      }
    }

    final created = CompanionMemory(
      id: 'memory-${DateTime.now().microsecondsSinceEpoch}',
      summary: draft.summary.trim(),
      source: draft.source,
    );
    await _persistMemories([created, ...current]);
    return MemorySaveResult(memory: created, created: true);
  }

  @override
  /// 更新单条记忆的置顶、回复使用等状态。
  Future<CompanionMemory> updateMemory(CompanionMemory memory) async {
    final current = loadMemories();
    final next = [
      for (final item in current) if (item.id == memory.id) memory else item,
    ];
    await _persistMemories(next);
    return memory;
  }

  @override
  Future<void> clearMemories() async {
    await _persistMemories(const []);
  }

  @override
  Future<void> deleteMemory(String id) async {
    final current = loadMemories();
    final next = current.where((memory) => memory.id != id).toList();
    await _persistMemories(next);
  }

  @override
  Future<void> resetProfile() async {
    final prefs = AppPrefs.instance;
    await prefs.remove(_companionNameKey);
    await prefs.remove(_userDisplayNameKey);
    await prefs.remove(_themeStyleKey);
    await prefs.remove(_energyLevelKey);
    await prefs.remove(_sensitivityLevelKey);
    await prefs.remove(_notificationsEnabledKey);
    await prefs.remove(_quietHoursEnabledKey);
    await prefs.remove(_quietHoursStartKey);
    await prefs.remove(_quietHoursEndKey);
    await prefs.remove(_apiBaseUrlKey);
  }

  @override
  /// 读取本地情绪趋势数据，后续可切换为真实统计接口。
  List<MoodPoint> loadMoodStats({int days = 30}) {
    return [
      MoodPoint(date: AppClock.daysFromToday(-8), score: 3),
      MoodPoint(date: AppClock.daysFromToday(-7), score: 4),
      MoodPoint(date: AppClock.daysFromToday(-6), score: 2),
      MoodPoint(date: AppClock.daysFromToday(-5), score: 5),
      MoodPoint(date: AppClock.daysFromToday(-4), score: 3),
      MoodPoint(date: AppClock.daysFromToday(-3), score: 4),
      MoodPoint(date: AppClock.daysFromToday(-2), score: 4),
    ];
  }

  Future<void> _persistMemories(List<CompanionMemory> memories) {
    return AppPrefs.instance.setString(
      _memoriesKey,
      jsonEncode(memories.map((memory) => memory.toJson()).toList()),
    );
  }

  String _normalizeMemory(String text) {
    return text.replaceAll(RegExp(r'\s+'), '').trim();
  }
}
