import '../../features/diary/domain/diary_entry.dart';
import '../../features/settings/domain/settings_overview.dart';

/// 从聊天和日记里抽取“值得长期记住的信息”的统一接口。
abstract class MemoryExtractionService {
  List<CompanionMemoryDraft> extractFromChat(String input);

  List<CompanionMemoryDraft> extractFromDiary(DiaryEntry entry);
}

/// 基于规则的本地提炼实现，先把接口约定和数据流跑通。
class LocalMemoryExtractionService implements MemoryExtractionService {
  @override
  List<CompanionMemoryDraft> extractFromChat(String input) {
    final text = input.trim();
    if (text.isEmpty) {
      return const [];
    }

    final results = <CompanionMemoryDraft>[];
    _addIfRelevant(
      results,
      _containsAny(text, const ['温柔提醒', '别催我', '不想被催', '轻一点提醒'])
          ? const CompanionMemoryDraft(
              summary: '你更喜欢被温柔提醒，而不是被催着往前走。',
              source: '互动偏好',
            )
          : null,
    );
    _addIfRelevant(
      results,
      _containsAny(text, const ['周五']) &&
              _containsAny(text, const ['累', '疲惫', '精疲力尽', '撑不住'])
          ? const CompanionMemoryDraft(
              summary: '你到了周五往往会更疲惫，需要一点缓冲。',
              source: '聊天观察',
            )
          : null,
    );
    _addIfRelevant(
      results,
      _containsAny(text, const ['妈妈', '家人', '爸妈', '父母', '家里人']) &&
              _containsAny(text, const ['电话', '联系', '惦记', '担心', '重要'])
          ? const CompanionMemoryDraft(
              summary: '你很在意和家人的联系，这件事会一直放在心上。',
              source: '聊天观察',
            )
          : null,
    );
    _addIfRelevant(
      results,
      _containsAny(text, const ['想静静', '别打扰', '一个人待会', '需要安静'])
          ? const CompanionMemoryDraft(
              summary: '当压力上来的时候，你会更需要安静一点的陪伴。',
              source: '互动偏好',
            )
          : null,
    );
    _addIfRelevant(
      results,
      _containsAny(text, const ['夸夸我', '鼓励我', '没动力', '撑不住了'])
          ? const CompanionMemoryDraft(
              summary: '在低能量的时候，你会更需要被肯定和鼓励。',
              source: '互动偏好',
            )
          : null,
    );
    return _dedupe(results);
  }

  @override
  List<CompanionMemoryDraft> extractFromDiary(DiaryEntry entry) {
    final text = '${entry.rawContent} ${entry.polishedContent}'.trim();
    final results = <CompanionMemoryDraft>[];

    if (entry.moodScore <= 2) {
      results.add(
        const CompanionMemoryDraft(
          summary: '你状态低的时候，更适合先缓一缓，再处理任务。',
          source: '日记提炼',
        ),
      );
    }
    if (_containsAny(text, const ['妈妈', '家人', '爸妈', '父母', '家里'])) {
      results.add(
        const CompanionMemoryDraft(
          summary: '家人的状态会明显牵动你的情绪。',
          source: '日记提炼',
        ),
      );
    }
    if (_containsAny(text, const ['周报', '加班', '工作', '开会', '输出'])) {
      results.add(
        const CompanionMemoryDraft(
          summary: '高强度输出之后，你需要一点独处和缓冲。',
          source: '日记提炼',
        ),
      );
    }

    return _dedupe(results);
  }

  /// 只在命中规则时写入草稿，避免外层堆太多 if 分支。
  void _addIfRelevant(
    List<CompanionMemoryDraft> results,
    CompanionMemoryDraft? draft,
  ) {
    if (draft == null) {
      return;
    }
    results.add(draft);
  }

  bool _containsAny(String text, List<String> keywords) {
    return keywords.any(text.contains);
  }

  /// 去重后再落库，避免同一句偏好在多个入口被重复保存。
  List<CompanionMemoryDraft> _dedupe(List<CompanionMemoryDraft> items) {
    final seen = <String>{};
    final results = <CompanionMemoryDraft>[];
    for (final item in items) {
      final key = item.summary.trim();
      if (seen.add(key)) {
        results.add(item);
      }
    }
    return results;
  }
}
