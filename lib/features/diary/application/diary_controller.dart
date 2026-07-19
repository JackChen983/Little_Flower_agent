import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_clock.dart';
import '../../../core/memory/memory_extraction_provider.dart';
import '../../../core/memory/memory_extraction_service.dart';
import '../../../core/utils/date_labels.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/data/settings_repository.dart';
import '../../settings/domain/settings_overview.dart';
import '../data/api_diary_repository.dart';
import '../data/diary_repository.dart';
import '../domain/diary_entry.dart';

/// 日记仓储提供者，优先接真实后端接口。
final diaryRepositoryProvider = Provider<DiaryRepository>((ref) {
  return ApiDiaryRepository(
    settingsRepository: ref.read(settingsRepositoryProvider),
  );
});

/// 日记页主控制器，负责月份切换、素材追加、生成和记忆提炼。
final diaryControllerProvider =
    NotifierProvider<DiaryController, DiaryState>(DiaryController.new);

/// 日记页状态：当前月份、选中日期、当月条目和生成中状态。
class DiaryState {
  const DiaryState({
    required this.month,
    required this.selectedDate,
    required this.entries,
    required this.isGenerating,
    required this.isLoading,
  });

  final DateTime month;
  final DateTime selectedDate;
  final List<DiaryEntry> entries;
  final bool isGenerating;
  final bool isLoading;

  DiaryEntry? get selectedEntry {
    for (final entry in entries) {
      if (isSameDay(entry.date, selectedDate)) {
        return entry;
      }
    }
    return null;
  }

  DiaryState copyWith({
    DateTime? month,
    DateTime? selectedDate,
    List<DiaryEntry>? entries,
    bool? isGenerating,
    bool? isLoading,
  }) {
    return DiaryState(
      month: month ?? this.month,
      selectedDate: selectedDate ?? this.selectedDate,
      entries: entries ?? this.entries,
      isGenerating: isGenerating ?? this.isGenerating,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class DiaryController extends Notifier<DiaryState> {
  late final DiaryRepository _repository;
  late final SettingsRepository _settingsRepository;
  late final MemoryExtractionService _memoryExtractionService;

  @override
  /// 初始化默认月份，并异步拉取当月日记列表。
  DiaryState build() {
    _repository = ref.read(diaryRepositoryProvider);
    _settingsRepository = ref.read(settingsRepositoryProvider);
    _memoryExtractionService = ref.read(memoryExtractionServiceProvider);
    final today = AppClock.today;
    final nextState = DiaryState(
      month: DateTime(today.year, today.month),
      selectedDate: today,
      entries: const [],
      isGenerating: false,
      isLoading: true,
    );
    unawaited(_reloadMonthSafely(nextState.month, selectedDate: today));
    return nextState;
  }

  /// 选择具体日期，必要时同步切换月份并刷新列表。
  void selectDate(DateTime date) {
    final month = DateTime(date.year, date.month);
    final monthChanged =
        month.year != state.month.year || month.month != state.month.month;
    if (!monthChanged) {
      state = state.copyWith(selectedDate: date);
      return;
    }
    state = state.copyWith(month: month, selectedDate: date);
    unawaited(_reloadMonthSafely(month, selectedDate: date));
  }

  void selectMonth(DateTime month) {
    final normalizedMonth = DateTime(month.year, month.month);
    final selectedDate = isSameDay(state.selectedDate, AppClock.today) &&
            state.selectedDate.year == normalizedMonth.year &&
            state.selectedDate.month == normalizedMonth.month
        ? state.selectedDate
        : DateTime(normalizedMonth.year, normalizedMonth.month, 1);

    state = state.copyWith(month: normalizedMonth, selectedDate: selectedDate);
    unawaited(_reloadMonthSafely(normalizedMonth, selectedDate: selectedDate));
  }

  /// 从聊天或其他入口写入日记素材，不立即打断用户对话。
  Future<void> addMaterialFromChat(String material, {DateTime? date}) async {
    final targetDate = date ?? AppClock.today;
    final entry = await _repository.addMaterial(date: targetDate, material: material);
    final nextMonth = DateTime(targetDate.year, targetDate.month);
    state = state.copyWith(
      month: nextMonth,
      selectedDate: targetDate,
      entries: _replaceOrAppend(entry),
      isLoading: false,
    );
  }

  /// 为当前选中日期生成一篇完整日记。
  Future<void> generateSelectedDiary() async {
    state = state.copyWith(isGenerating: true);
    try {
      final generated = await _repository.generateDiary(state.selectedDate);
      final nextEntries = _replaceOrAppend(generated);
      state = state.copyWith(entries: nextEntries);
    } finally {
      state = state.copyWith(isGenerating: false);
    }
  }

  Future<void> regenerateSelectedDiary(DiaryWritingStyle style) async {
    final current = state.selectedEntry;
    if (current == null) {
      return;
    }
    final updated = await _repository.regenerateDiary(id: current.id, style: style);
    state = state.copyWith(entries: _replaceOrAppend(updated));
  }

  /// 将一篇日记里的信息提炼成长记忆，供聊天后续使用。
  Future<MemoryCaptureResult> captureMemoriesFromEntry(DiaryEntry entry) async {
    final drafts = _memoryExtractionService.extractFromDiary(entry);
    var createdCount = 0;
    for (final draft in drafts) {
      final result = await _settingsRepository.saveMemoryDraft(draft);
      if (result.created) {
        createdCount += 1;
      }
    }
    if (createdCount > 0) {
      ref.invalidate(settingsControllerProvider);
    }
    return MemoryCaptureResult(
      detectedCount: drafts.length,
      createdCount: createdCount,
    );
  }

  List<DiaryEntry> _replaceOrAppend(DiaryEntry entry) {
    final items = [...state.entries];
    final index = items.indexWhere((item) => item.id == entry.id);
    if (index >= 0) {
      items[index] = entry;
    } else {
      items.add(entry);
    }
    items.sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  Future<void> _reloadMonth(
    DateTime month, {
    required DateTime selectedDate,
  }) async {
    final entries = await _repository.listByMonth(month);
    state = state.copyWith(
      month: DateTime(month.year, month.month),
      selectedDate: selectedDate,
      entries: entries,
      isLoading: false,
    );
  }

  Future<void> _reloadMonthSafely(
    DateTime month, {
    required DateTime selectedDate,
  }) async {
    state = state.copyWith(
      month: DateTime(month.year, month.month),
      selectedDate: selectedDate,
      isLoading: true,
    );
    try {
      await _reloadMonth(month, selectedDate: selectedDate);
    } catch (_) {
      state = state.copyWith(isLoading: false);
      // 日期切换属于被动刷新，失败时保留当前页面状态，避免打断用户操作。
    }
  }
}
