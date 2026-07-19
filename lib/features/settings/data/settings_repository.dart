import '../domain/settings_overview.dart';

/// 设置模块仓储接口：本地 mock 和后端实现都遵循这一层协议。
abstract class SettingsRepository {
  Future<CompanionProfile> loadProfile();

  Future<void> saveProfile(CompanionProfile profile);

  /// Mirrors `GET /api/memory/list`.
  List<CompanionMemory> loadMemories();

  /// Mirrors `POST /api/memory/upsert`.
  Future<MemorySaveResult> saveMemoryDraft(CompanionMemoryDraft draft);

  /// Mirrors `PATCH /api/memory/{id}`.
  Future<CompanionMemory> updateMemory(CompanionMemory memory);

  Future<void> clearMemories();

  /// Mirrors `DELETE /api/memory/list`.
  Future<void> deleteMemory(String id);

  Future<void> resetProfile();

  /// Mirrors `GET /api/mood/stats?days=30`.
  List<MoodPoint> loadMoodStats({int days = 30});
}
