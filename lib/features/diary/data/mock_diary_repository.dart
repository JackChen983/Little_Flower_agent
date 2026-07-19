import 'dart:async';
import 'dart:convert';

import '../../../core/constants/app_clock.dart';
import '../../../core/storage/app_prefs.dart';
import '../../../core/utils/date_labels.dart';
import '../domain/diary_entry.dart';
import 'diary_repository.dart';

/// 日记模块的本地仓储实现，负责素材累积、生成和重写。
class MockDiaryRepository implements DiaryRepository {
  MockDiaryRepository() : _entries = _loadEntries();

  static const _entriesKey = 'diary.entries';
  final List<DiaryEntry> _entries;

  /// 优先读取本地缓存，没有时回填几篇演示日记。
  static List<DiaryEntry> _loadEntries() {
    final raw = AppPrefs.instance.getString(_entriesKey);
    if (raw != null && raw.isNotEmpty) {
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => DiaryEntry.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    return [
      DiaryEntry(
        id: 'diary-2026-07-17',
        date: AppClock.today,
        rawContent:
            '上午把周报终于交了；午后有点空；傍晚路过便利店吹到晚风；整个人松下来。',
        polishedContent:
            '今天终于把周报交了，悬着的那口气慢慢落下来。午后那阵短暂的空白，像是给脑袋重新留了口气。傍晚路过便利店时，晚风刚好吹过来，我忽然觉得这一天也没有那么难挨。',
        moodTag: '轻松',
        moodScore: 4,
      ),
      DiaryEntry(
        id: 'diary-2026-07-15',
        date: AppClock.daysFromToday(-2),
        rawContent: '开会很多；有点烦；但晚上把清单整理好了。',
        polishedContent:
            '会很多的一天难免让人心烦，好在晚上还是把零散的事情一点点收拾齐了。虽然过程不轻松，但我没有让这一天彻底失控。',
        moodTag: '稳住',
        moodScore: 3,
      ),
      DiaryEntry(
        id: 'diary-2026-07-12',
        date: AppClock.daysFromToday(-5),
        rawContent: '和朋友吃饭聊了很久；心情不错；回来很晚。',
        polishedContent:
            '晚上和朋友聊了很久，话题从工作拐到生活，再拐回一些没说出口的心事。回家虽然晚了，但那种被理解的感觉还留着，挺暖的。',
        moodTag: '开心',
        moodScore: 5,
      ),
    ];
  }

  @override
  Future<List<DiaryEntry>> listByMonth(DateTime month) async {
    final items = _entries
        .where((entry) =>
            entry.date.year == month.year && entry.date.month == month.month)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  @override
  Future<DiaryEntry?> getByDate(DateTime date) async {
    for (final entry in _entries) {
      if (isSameDay(entry.date, date)) {
        return entry;
      }
    }
    return null;
  }

  @override
  /// 给某天追加素材；如果当天还没有条目，则先创建一个待整理草稿。
  Future<DiaryEntry> addMaterial({
    required DateTime date,
    required String material,
  }) async {
    final existing = await getByDate(date);
    final trimmed = material.trim();
    if (existing == null) {
      final created = DiaryEntry(
        id: 'diary-${date.year}-${date.month}-${date.day}',
        date: date,
        rawContent: trimmed,
        polishedContent: '',
        moodTag: '待整理',
        moodScore: 3,
      );
      _entries.add(created);
      _persistEntries();
      return created;
    }

    final nextRaw = existing.rawContent.trim().isEmpty
        ? trimmed
        : '${existing.rawContent}; $trimmed';
    final updated = existing.copyWith(
      rawContent: nextRaw,
      polishedContent: '',
      moodTag: '待整理',
    );
    final index = _entries.indexWhere((entry) => entry.id == existing.id);
    _entries[index] = updated;
    _persistEntries();
    return updated;
  }

  @override
  /// 基于当日素材生成一篇可读的日记内容。
  Future<DiaryEntry> generateDiary(DateTime date) async {
    final existing = await getByDate(date);
    if (existing != null && existing.hasGenerated) {
      return existing;
    }

    final rawContent = existing?.rawContent.trim().isNotEmpty == true
        ? existing!.rawContent
        : '今天做了不少事，也终于记得给自己留一点缓冲。';
    final moodTag = _inferMoodTag(rawContent);
    final moodScore = _inferMoodScore(rawContent);
    final polished = _polishFromRaw(date, rawContent, moodTag);

    if (existing != null) {
      final updated = existing.copyWith(
        polishedContent: polished,
        moodTag: moodTag,
        moodScore: moodScore,
      );
      final index = _entries.indexWhere((entry) => entry.id == existing.id);
      _entries[index] = updated;
      _persistEntries();
      return updated;
    }

    final created = DiaryEntry(
      id: 'diary-${date.year}-${date.month}-${date.day}',
      date: date,
      rawContent: rawContent,
      polishedContent: polished,
      moodTag: moodTag,
      moodScore: moodScore,
    );
    _entries.add(created);
    _persistEntries();
    return created;
  }

  @override
  /// 按不同文风重写同一篇日记，不改动原始素材。
  Future<DiaryEntry> regenerateDiary({
    required String id,
    required DiaryWritingStyle style,
  }) async {
    final index = _entries.indexWhere((entry) => entry.id == id);
    if (index == -1) {
      throw StateError('Diary not found: $id');
    }

    final current = _entries[index];
    final polished = switch (style) {
      DiaryWritingStyle.concise =>
        _polishConcise(current.rawContent),
      DiaryWritingStyle.delicate =>
        _polishDelicate(current.rawContent),
      DiaryWritingStyle.personal =>
        _polishPersonal(current.rawContent),
    };

    final updated = current.copyWith(polishedContent: polished);
    _entries[index] = updated;
    _persistEntries();
    return updated;
  }

  void _persistEntries() {
    unawaited(
      AppPrefs.instance.setString(
        _entriesKey,
        jsonEncode(_entries.map((entry) => entry.toJson()).toList()),
      ),
    );
  }

  String _inferMoodTag(String rawContent) {
    if (rawContent.contains('烦') || rawContent.contains('累')) {
      return '需要缓一缓';
    }
    if (rawContent.contains('开心') || rawContent.contains('轻松')) {
      return '轻松';
    }
    return '平稳';
  }

  int _inferMoodScore(String rawContent) {
    if (rawContent.contains('烦') || rawContent.contains('累')) {
      return 2;
    }
    if (rawContent.contains('开心') ||
        rawContent.contains('轻松') ||
        rawContent.contains('顺利')) {
      return 4;
    }
    return 3;
  }

  String _polishFromRaw(DateTime date, String rawContent, String moodTag) {
    final segments = rawContent
        .split(';')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    final first = segments.isNotEmpty ? segments.first : rawContent;
    final second = segments.length > 1 ? segments[1] : '后来心情慢慢沉下来。';
    final third = segments.length > 2 ? segments[2] : '到晚上时，我终于能给自己留一点缓冲。';

    return '${fullDateLabel(date)}。先记住的是：$first。然后是$second。$third '
        '把这些零碎的感受串起来看，其实今天的我一直在努力照顾自己，心情也停在了“$moodTag”。';
  }

  String _polishConcise(String rawContent) {
    final preview = rawContent.replaceAll(';', '，');
    return '今天记下来的重点是：$preview。事情虽然不算轻，但我还是稳稳把这一天过下来了。';
  }

  String _polishDelicate(String rawContent) {
    final preview = rawContent.replaceAll(';', '。');
    return '今天的感受像一段慢慢展开的线：$preview。等事情一件件落定之后，心也跟着松开了一点。';
  }

  String _polishPersonal(String rawContent) {
    final preview = rawContent.replaceAll(';', '，');
    return '如果按我自己的口气来说，大概就是这样：$preview。虽然还是会累、会乱，但我已经比想象中更会接住自己了。';
  }
}
