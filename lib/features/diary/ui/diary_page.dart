/// 日记主页面：负责日期选择、月度列表和生成入口。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/constants/app_clock.dart';
import '../../../core/utils/date_labels.dart';
import '../application/diary_controller.dart';
import '../domain/diary_entry.dart';
import 'diary_detail_page.dart';

class DiaryPage extends ConsumerStatefulWidget {
  const DiaryPage({super.key});

  @override
  ConsumerState<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends ConsumerState<DiaryPage> {
  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final state = ref.watch(diaryControllerProvider);
    final entry = state.selectedEntry;
    final generatedCount = state.entries.where((item) => item.hasGenerated).length;
    final materialCount = state.entries.fold<int>(
      0,
      (sum, entry) => sum + entry.rawSegments.length,
    );
    final latestEntry = state.entries.isEmpty ? null : state.entries.first;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '我的日记',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '把聊天里的碎片、这一天的心情和最后写成的文字放在一起。',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: palette.textPrimary.withOpacity(0.7),
                            height: 1.5,
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _showQuickMaterialSheet,
                tooltip: '快速记录',
                icon: const Icon(Icons.edit_note_rounded),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '查看日期',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            fullDateLabel(state.selectedDate),
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: palette.textPrimary.withOpacity(0.72),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _DiaryStatChip(label: monthLabel(state.selectedDate)),
                    _DiaryStatChip(
                      label: entry == null ? '这天还没整理' : '这天已有内容',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.event_outlined, size: 16),
                      label: const Text('选择日期'),
                    ),
                    const SizedBox(width: 10),
                    if (!isSameDay(state.selectedDate, AppClock.today))
                      TextButton(
                        onPressed: () {
                          ref.read(diaryControllerProvider.notifier).selectDate(AppClock.today);
                        },
                        child: const Text('回到今天'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '这个月的留存',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _DiaryStatChip(label: '已写 ${state.entries.length} 天'),
                    _DiaryStatChip(label: '成文 $generatedCount 篇'),
                    _DiaryStatChip(label: '素材 $materialCount 条'),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  latestEntry == null
                      ? state.isLoading
                          ? '正在整理这个月的内容...'
                          : '这个月还没留下内容。可以先记一句今天最想留下来的话。'
                      : '最近一次整理是在 ${fullDateLabel(latestEntry.date)}，心情停在“${latestEntry.moodTag}”。',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullDateLabel(state.selectedDate),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 10),
                Text(
                  entry?.polishedContent ??
                      '这一天还没整理成日记。你可以先速记几句，再让我帮你整理成一篇更完整的文字。',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.6),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _DiaryStatChip(
                      label: entry == null
                          ? '状态：待记录'
                          : entry.hasGenerated
                              ? '心情：${entry.moodTag} ${_moodEmoji(entry.moodScore)}'
                              : '素材：${entry.rawSegments.length} 条',
                    ),
                    _DiaryStatChip(
                      label: isSameDay(state.selectedDate, AppClock.today) ? '今天' : '所选日期',
                    ),
                  ],
                ),
                if (entry != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '素材碎片 (${entry.rawSegments.length})',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          entry.rawSegments.take(4).join('\n'),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                height: 1.5,
                                color: palette.textPrimary.withOpacity(0.78),
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _showQuickMaterialSheet,
                        icon: const Icon(Icons.add_comment_outlined),
                        label: const Text('补一条素材'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PopupMenuButton<DiaryWritingStyle>(
                        onSelected: entry == null
                            ? null
                            : (style) async {
                                try {
                                  await ref
                                      .read(diaryControllerProvider.notifier)
                                      .regenerateSelectedDiary(style);
                                } catch (error) {
                                  if (!context.mounted) {
                                    return;
                                  }
                                  _showError('$error');
                                }
                              },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: DiaryWritingStyle.concise,
                            child: Text('更简洁'),
                          ),
                          PopupMenuItem(
                            value: DiaryWritingStyle.delicate,
                            child: Text('更细腻'),
                          ),
                          PopupMenuItem(
                            value: DiaryWritingStyle.personal,
                            child: Text('更像我说话'),
                          ),
                        ],
                        enabled: entry != null,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: entry == null
                                ? palette.background
                                : palette.primary.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.auto_fix_high_rounded,
                                size: 18,
                                color: palette.textPrimary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '换个写法',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: state.isGenerating
                      ? null
                      : () async {
                          if (entry?.hasGenerated == true) {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (context) => DiaryDetailPage(entry: entry!),
                              ),
                            );
                            return;
                          }
                          try {
                            await ref
                                .read(diaryControllerProvider.notifier)
                                .generateSelectedDiary();
                          } catch (error) {
                            if (!context.mounted) {
                              return;
                            }
                            _showError('$error');
                          }
                        },
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: Text(
                    entry?.hasGenerated == true
                        ? '查看这篇日记'
                        : isSameDay(state.selectedDate, AppClock.today)
                            ? '整理今天的日记'
                            : '整理这一天的日记',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '本月条目',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                if (state.entries.isEmpty)
                  state.isLoading
                      ? const _LoadingHint(label: '正在读取这个月的日记...')
                      : Text(
                          '这个月还没有条目，先从今天的一个瞬间开始记。',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
                        )
                else
                  for (final item in state.entries) ...[
                    _DiaryEntryTile(
                      entry: item,
                      selected: isSameDay(item.date, state.selectedDate),
                      onTap: () {
                        ref.read(diaryControllerProvider.notifier).selectDate(item.date);
                      },
                      onOpen: () async {
                        ref.read(diaryControllerProvider.notifier).selectDate(item.date);
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (context) => DiaryDetailPage(entry: item),
                          ),
                        );
                      },
                    ),
                    if (item != state.entries.last) const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showQuickMaterialSheet() async {
    final controller = TextEditingController();
    String? errorText;

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        final palette = AppTheme.colorsOf(bottomSheetContext);
        final selectedDate = ref.read(diaryControllerProvider).selectedDate;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.textPrimary.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '快速记一句',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '会记在 ${fullDateLabel(selectedDate)} 这一天里。',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: palette.textPrimary.withOpacity(0.68),
                              ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: controller,
                          autofocus: true,
                          maxLines: 4,
                          decoration: InputDecoration(
                            labelText: '素材内容',
                            hintText: '例如：傍晚走回来的风有点舒服，心也松下来了',
                            errorText: errorText,
                          ),
                          onChanged: (_) {
                            if (errorText != null) {
                              setModalState(() {
                                errorText = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('取消'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  final text = controller.text.trim();
                                  if (text.isEmpty) {
                                    setModalState(() {
                                      errorText = '先写一句再保存';
                                    });
                                    return;
                                  }
                                  Navigator.of(context).pop(text);
                                },
                                child: const Text('保存'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    controller.dispose();
    if (result == null || result.trim().isEmpty) {
      return;
    }
    try {
      await ref.read(diaryControllerProvider.notifier).addMaterialFromChat(
            result,
            date: ref.read(diaryControllerProvider).selectedDate,
          );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError('$error');
    }
  }

  String _moodEmoji(int score) {
    return switch (score) {
      5 => '😊',
      4 => '😌',
      3 => '🙂',
      2 => '😕',
      _ => '😮‍💨',
    };
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _pickDate() async {
    final currentDate = ref.read(diaryControllerProvider).selectedDate;
    final today = AppClock.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: DateTime(today.year - 1, 1, 1),
      lastDate: today,
    );
    if (picked == null) {
      return;
    }
    ref.read(diaryControllerProvider.notifier).selectDate(picked);
  }
}

class _LoadingHint extends StatelessWidget {
  const _LoadingHint({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Row(
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: palette.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: palette.textPrimary.withOpacity(0.72),
                ),
          ),
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}

class _DiaryStatChip extends StatelessWidget {
  const _DiaryStatChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textPrimary.withOpacity(0.78),
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _DiaryEntryTile extends StatelessWidget {
  const _DiaryEntryTile({
    required this.entry,
    required this.selected,
    required this.onTap,
    required this.onOpen,
  });

  final DiaryEntry entry;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? palette.primary.withOpacity(0.1) : palette.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? palette.primary.withOpacity(0.28) : Colors.transparent,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    fullDateLabel(entry.date),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                if (entry.hasGenerated)
                  TextButton(
                    onPressed: onOpen,
                    child: const Text('查看'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              entry.hasGenerated ? entry.polishedContent : entry.rawContent,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: palette.textPrimary.withOpacity(0.82),
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _DiaryStatChip(
                  label: entry.hasGenerated
                      ? '心情：${entry.moodTag}'
                      : '素材：${entry.rawSegments.length} 条',
                ),
                _DiaryStatChip(
                  label: entry.hasGenerated ? '已整理' : '待整理',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
