import '../domain/diary_entry.dart';

/// 日记仓储异常：用于把后端或本地存储问题转成可读提示。
class DiaryRepositoryException implements Exception {
  const DiaryRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 日记模块仓储接口：约定列表、生成、重写和素材追加能力。
abstract class DiaryRepository {
  /// 对齐 `GET /api/diary/list?month=YYYY-MM`。
  Future<List<DiaryEntry>> listByMonth(DateTime month);

  Future<DiaryEntry?> getByDate(DateTime date);

  Future<DiaryEntry> addMaterial({
    required DateTime date,
    required String material,
  });

  /// 对齐 `POST /api/diary/generate`。
  Future<DiaryEntry> generateDiary(DateTime date);

  /// 对齐 `POST /api/diary/regenerate`。
  Future<DiaryEntry> regenerateDiary({
    required String id,
    required DiaryWritingStyle style,
  });
}
