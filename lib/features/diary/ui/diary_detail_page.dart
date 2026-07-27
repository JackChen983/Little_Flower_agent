// 日记详情页：展示单篇日记正文、风格切换和记忆提炼动作。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/utils/date_labels.dart';
import '../../chat/application/chat_controller.dart';
import '../application/diary_controller.dart';
import '../domain/diary_entry.dart';

class DiaryDetailPage extends ConsumerStatefulWidget {
  const DiaryDetailPage({super.key, required this.entry});

  final DiaryEntry entry;

  @override
  ConsumerState<DiaryDetailPage> createState() => _DiaryDetailPageState();
}

class _DiaryDetailPageState extends ConsumerState<DiaryDetailPage> {
  bool _showRaw = false;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final state = ref.watch(diaryControllerProvider);
    final currentEntry = state.entries.firstWhere(
      (entry) => entry.id == widget.entry.id,
      orElse: () => widget.entry,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        title: Text(fullDateLabel(currentEntry.date)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: palette.secondary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '心情：${currentEntry.moodTag} ${_moodEmoji(currentEntry.moodScore)}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  currentEntry.polishedContent.isEmpty
                      ? '这一天还没整理成完整日记。'
                      : currentEntry.polishedContent,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        height: 1.7,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: () {
              setState(() {
                _showRaw = !_showRaw;
              });
            },
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '原文碎片',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      Icon(
                        _showRaw
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                      ),
                    ],
                  ),
                  if (_showRaw) ...[
                    const SizedBox(height: 12),
                    Text(
                      currentEntry.rawSegments.join('\n'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            height: 1.6,
                            color: palette.textPrimary.withValues(alpha: 0.82),
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    setState(() {
                      _showRaw = !_showRaw;
                    });
                  },
                  icon: const Icon(Icons.notes_rounded),
                  label: Text(_showRaw ? '收起原文' : '查看原文'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PopupMenuButton<DiaryWritingStyle>(
                  onSelected: (style) async {
                    try {
                      await ref
                          .read(diaryControllerProvider.notifier)
                          .regenerateSelectedDiary(style);
                    } catch (error) {
                      if (!mounted || !context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('$error')),
                      );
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
                  child: const _ActionButton(
                    icon: Icons.auto_fix_high_rounded,
                    label: '重新生成',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () async {
              final result = await ref
                  .read(diaryControllerProvider.notifier)
                  .captureMemoriesFromEntry(currentEntry);
              if (!mounted || !context.mounted) {
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    result.createdCount > 0
                        ? '已写入 ${result.createdCount} 条记忆'
                        : result.detectedCount > 0
                            ? '这些记忆之前已经记下了'
                            : '这篇日记暂时还没有适合写入的长期记忆',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('写入记忆'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              await ref
                  .read(chatControllerProvider.notifier)
                  .shareDiaryReflection(currentEntry);
              if (!mounted || !context.mounted) {
                return;
              }
              context.go('/chat');
            },
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: const Text('分享给 AI 聊聊'),
          ),
        ],
      ),
    );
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
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: palette.textPrimary),
          const SizedBox(width: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}
