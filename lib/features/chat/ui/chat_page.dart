// 聊天主页面：承载会话切换、消息流、快捷操作和输入区。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/constants/app_clock.dart';
import '../../../core/utils/date_labels.dart';
import '../../plan/application/plan_controller.dart';
import '../../settings/application/settings_provider.dart';
import '../application/chat_controller.dart';
import '../domain/chat_mode.dart';
import '../domain/chat_session.dart';
import '../domain/message.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/quick_action_bar.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key});

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final _scrollController = ScrollController();
  bool _overviewExpanded = false;
  String? _lastAutoScrolledSessionId;
  int _lastAutoScrolledMessageCount = -1;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final isCompactLayout =
        mediaQuery.size.height < 820 || mediaQuery.size.width < 390;
    final keyboardVisible = mediaQuery.viewInsets.bottom > 0;
    final palette = AppTheme.colorsOf(context);
    final chatState = ref.watch(chatControllerProvider);
    final profile = ref.watch(companionProfileProvider);
    final companionName = profile?.companionName ?? '晚风';
    final currentSession = chatState.sessions.firstWhere(
      (session) => session.id == chatState.currentSessionId,
      orElse: () => ChatSessionSummary(
        id: '',
        title: '新的聊天',
        updatedAt: AppClock.atTime(hour: 8, minute: 30),
        preview: '',
        messageCount: 1,
      ),
    );

    final sessionChanged =
        _lastAutoScrolledSessionId != chatState.currentSessionId;
    final messageCountChanged =
        _lastAutoScrolledMessageCount != chatState.messages.length;
    if (sessionChanged || messageCountChanged) {
      _lastAutoScrolledSessionId = chatState.currentSessionId;
      _lastAutoScrolledMessageCount = chatState.messages.length;
      _scheduleScrollToLatest(jumpToBottom: sessionChanged);
    }

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCompactLayout ? 16 : 20,
              isCompactLayout ? 8 : 12,
              isCompactLayout ? 16 : 20,
              isCompactLayout ? 6 : 10,
            ),
            child: Row(
              children: [
                Container(
                  width: isCompactLayout ? 40 : 44,
                  height: isCompactLayout ? 40 : 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(
                      isCompactLayout ? 14 : 16,
                    ),
                  ),
                  child: Icon(
                    Icons.waving_hand_rounded,
                    color: palette.primary,
                  ),
                ),
                SizedBox(width: isCompactLayout ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        companionName,
                        style:
                            (isCompactLayout
                                    ? Theme.of(context).textTheme.titleSmall
                                    : Theme.of(context).textTheme.titleMedium)
                                ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              currentSession.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: palette.textPrimary.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                            ),
                          ),
                          if (chatState.isResponding) ...[
                            const SizedBox(width: 8),
                            const _StatusBadge(
                              label: '正在回复',
                              highlighted: true,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: isCompactLayout ? VisualDensity.compact : null,
                  onPressed: () => context.push('/companion'),
                  tooltip: '自由对话',
                  icon: const Icon(Icons.graphic_eq_rounded),
                ),
                IconButton(
                  visualDensity: isCompactLayout ? VisualDensity.compact : null,
                  onPressed: _showSessionSheet,
                  tooltip: '聊天会话',
                  icon: const Icon(Icons.history_rounded),
                ),
                PopupMenuButton<_ChatMenuAction>(
                  onSelected: (action) async {
                    switch (action) {
                      case _ChatMenuAction.diary:
                        ref
                            .read(chatControllerProvider.notifier)
                            .selectMode(ChatMode.diary);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已切到记录今天模式')),
                        );
                        break;
                      case _ChatMenuAction.plan:
                        ref
                            .read(chatControllerProvider.notifier)
                            .selectMode(ChatMode.plan);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已切到计划模式')),
                        );
                        break;
                      case _ChatMenuAction.memory:
                        context.go('/me');
                        break;
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: _ChatMenuAction.diary,
                      child: Text('记录今天'),
                    ),
                    PopupMenuItem(
                      value: _ChatMenuAction.plan,
                      child: Text('拆成计划'),
                    ),
                    PopupMenuItem(
                      value: _ChatMenuAction.memory,
                      child: Text('去记忆管理'),
                    ),
                  ],
                  icon: const Icon(Icons.more_horiz_rounded),
                ),
              ],
            ),
          ),
          if (!keyboardVisible)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, isCompactLayout ? 4 : 8),
              child: _ConversationOverviewCard(
                session: currentSession,
                currentMode: chatState.mode,
                latestTopic: _latestUserTopic(chatState.messages),
                isResponding: chatState.isResponding,
                compact: isCompactLayout,
                expanded: _overviewExpanded,
                onToggleExpanded: () {
                  setState(() {
                    _overviewExpanded = !_overviewExpanded;
                  });
                },
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(
                16,
                keyboardVisible ? 0 : (isCompactLayout ? 4 : 8),
                16,
                keyboardVisible ? 8 : 16,
              ),
              itemBuilder: (context, index) {
                final message = chatState.messages[index];
                final previous = index > 0
                    ? chatState.messages[index - 1]
                    : null;
                final showDateDivider =
                    previous == null || !isSameDay(previous.time, message.time);

                return Padding(
                  padding: EdgeInsets.only(
                    top: showDateDivider ? 6 : 0,
                    bottom: 12,
                  ),
                  child: Column(
                    children: [
                      if (showDateDivider) ...[
                        _ChatDateDivider(label: _chatDateLabel(message.time)),
                        const SizedBox(height: 12),
                      ],
                      ChatBubble(
                        message: message,
                        timeLabel: _messageTimeLabel(message.time),
                        onLongPress:
                            message.content.trim().isEmpty ||
                                message.status == MessageStatus.streaming
                            ? null
                            : () {
                                _showMessageActions(message);
                              },
                        onAcceptPlan:
                            message.planCard == null ||
                                message.planCard!.accepted
                            ? null
                            : () async {
                                try {
                                  await ref
                                      .read(planControllerProvider.notifier)
                                      .acceptPlanCard(message.planCard!);
                                  await ref
                                      .read(chatControllerProvider.notifier)
                                      .markPlanAccepted(message.id);
                                  if (!context.mounted) {
                                    return;
                                  }
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('计划已加入待办列表')),
                                  );
                                } catch (error) {
                                  if (!context.mounted) {
                                    return;
                                  }
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$error')),
                                  );
                                }
                              },
                        onAdjustPlan:
                            message.planCard == null ||
                                message.planCard!.accepted
                            ? null
                            : () async {
                                final updatedPlanCard =
                                    await _showPlanCardEditor(
                                      message.planCard!,
                                    );
                                if (updatedPlanCard == null || !mounted) {
                                  return;
                                }
                                await ref
                                    .read(chatControllerProvider.notifier)
                                    .updatePlanCard(
                                      messageId: message.id,
                                      planCard: updatedPlanCard,
                                    );
                                if (!context.mounted) {
                                  return;
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('这张计划卡已经按你的想法改好了'),
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                );
              },
              itemCount: chatState.messages.length,
            ),
          ),
          if (chatState.isResponding && !keyboardVisible)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _ReplyingBanner(),
            ),
          if (!keyboardVisible) ...[
            QuickActionBar(
              selectedMode: chatState.mode,
              compact: isCompactLayout,
              onModeSelected: (mode) {
                ref.read(chatControllerProvider.notifier).selectMode(mode);
              },
            ),
            SizedBox(height: isCompactLayout ? 6 : 10),
          ],
          ChatInputBar(
            mode: chatState.mode,
            isBusy: chatState.isResponding,
            compact: isCompactLayout,
            keyboardVisible: keyboardVisible,
            onSend: (text) {
              ref.read(chatControllerProvider.notifier).sendMessage(text);
            },
          ),
        ],
      ),
    );
  }

  void _scheduleScrollToLatest({bool jumpToBottom = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      final targetOffset = _scrollController.position.maxScrollExtent;
      if (jumpToBottom) {
        _scrollController.jumpTo(targetOffset);
        return;
      }
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _showMessageActions(Message message) async {
    final palette = AppTheme.colorsOf(context);
    final action = await showModalBottomSheet<_MessageAction>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.textPrimary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  message.isUser ? '这句话想怎么用？' : '这段陪伴想怎么处理？',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message.content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textPrimary.withValues(alpha: 0.68),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                _MessageActionTile(
                  icon: Icons.bookmark_add_outlined,
                  title: '保存为记忆',
                  subtitle: '提炼成长期可用的偏好或观察',
                  onTap: () => Navigator.of(
                    bottomSheetContext,
                  ).pop(_MessageAction.memory),
                ),
                _MessageActionTile(
                  icon: Icons.menu_book_outlined,
                  title: '送去日记',
                  subtitle: '留作这一天的整理线索',
                  onTap: () => Navigator.of(
                    bottomSheetContext,
                  ).pop(_MessageAction.diary),
                ),
                _MessageActionTile(
                  icon: Icons.event_note_outlined,
                  title: '生成计划',
                  subtitle: '把这句话拆成一张计划卡',
                  onTap: () =>
                      Navigator.of(bottomSheetContext).pop(_MessageAction.plan),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) {
      return;
    }

    switch (action) {
      case _MessageAction.memory:
        final summary = await _showMemoryDraftDialog(message.content);
        if (summary == null || !mounted) {
          return;
        }
        final result = await ref
            .read(chatControllerProvider.notifier)
            .saveMessageAsMemory(message: message, summary: summary);
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.created ? '已存成一条记忆' : '这条记忆已经存在了')),
        );
        break;
      case _MessageAction.diary:
        try {
          await ref
              .read(chatControllerProvider.notifier)
              .addMessageToDiary(message);
        } catch (error) {
          if (!mounted) {
            return;
          }
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$error')));
        }
        break;
      case _MessageAction.plan:
        try {
          await ref
              .read(chatControllerProvider.notifier)
              .generatePlanFromMessage(message);
          if (!mounted) {
            return;
          }
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('已经帮你生成一张计划卡')));
        } catch (error) {
          if (!mounted) {
            return;
          }
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$error')));
        }
        break;
    }
  }

  Future<String?> _showMemoryDraftDialog(String initialValue) async {
    final controller = TextEditingController(text: initialValue.trim());
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('保存为记忆'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: '记忆内容',
              hintText: '例如：你更喜欢先安静一下，再聊解决办法',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final text = controller.text.trim();
                if (text.isEmpty) {
                  return;
                }
                Navigator.of(dialogContext).pop(text);
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    return result;
  }

  Future<PlanCardData?> _showPlanCardEditor(PlanCardData planCard) async {
    final titleController = TextEditingController(text: planCard.title);
    final subtitleController = TextEditingController(text: planCard.subtitle);
    final taskDrafts = [
      for (var index = 0; index < planCard.tasks.length; index++)
        _EditablePlanTaskDraft(
          id: 'task_$index',
          title: planCard.tasks[index].title,
          scheduledTime: _parsePlanTaskTimeLabel(
            planCard.tasks[index].timeLabel,
          ),
        ),
    ];
    String? errorText;

    final result = await showModalBottomSheet<PlanCardData>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        final palette = AppTheme.colorsOf(bottomSheetContext);
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> pickTaskDate(_EditablePlanTaskDraft draft) async {
              final picked = await showDatePicker(
                context: context,
                initialDate: draft.scheduledTime,
                firstDate: AppClock.today,
                lastDate: DateTime(2027, 12, 31),
              );
              if (picked == null) {
                return;
              }
              setModalState(() {
                final current = draft.scheduledTime;
                draft.scheduledTime = DateTime(
                  picked.year,
                  picked.month,
                  picked.day,
                  current.hour,
                  current.minute,
                );
              });
            }

            Future<void> pickTaskTime(_EditablePlanTaskDraft draft) async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(draft.scheduledTime),
              );
              if (picked == null) {
                return;
              }
              setModalState(() {
                final current = draft.scheduledTime;
                draft.scheduledTime = DateTime(
                  current.year,
                  current.month,
                  current.day,
                  picked.hour,
                  picked.minute,
                );
              });
            }

            void addTask() {
              final fallbackBase = taskDrafts.isEmpty
                  ? AppClock.atTime(hour: 19)
                  : taskDrafts.last.scheduledTime.add(const Duration(hours: 1));
              setModalState(() {
                taskDrafts.add(
                  _EditablePlanTaskDraft(
                    id: 'task_${DateTime.now().microsecondsSinceEpoch}',
                    title: '',
                    scheduledTime: fallbackBase,
                  ),
                );
              });
            }

            void submit() {
              final title = titleController.text.trim();
              final subtitle = subtitleController.text.trim();
              final validTasks = taskDrafts
                  .where((task) => task.title.trim().isNotEmpty)
                  .map(
                    (task) => PlanTask(
                      title: task.title.trim(),
                      timeLabel: _formatPlanTaskTime(task.scheduledTime),
                    ),
                  )
                  .toList();

              if (title.isEmpty) {
                setModalState(() {
                  errorText = '先给这张计划卡起个名字吧。';
                });
                return;
              }
              if (validTasks.isEmpty) {
                setModalState(() {
                  errorText = '至少保留一条具体步骤，计划才更好执行。';
                });
                return;
              }

              if (!context.mounted) {
                return;
              }
              Navigator.of(context).pop(
                PlanCardData(
                  title: title,
                  subtitle: subtitle.isEmpty ? '我按你的调整更新了一版。' : subtitle,
                  tasks: validTasks,
                  accepted: false,
                ),
              );
            }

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
                              color: palette.textPrimary.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '调整计划卡',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '把步骤改得更像你真的愿意去做的样子。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: palette.textPrimary.withValues(
                                  alpha: 0.66,
                                ),
                              ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: titleController,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: '计划标题',
                            hintText: '例如：今晚收一下工作尾巴',
                          ),
                          onChanged: (_) {
                            if (errorText != null) {
                              setModalState(() {
                                errorText = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: subtitleController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: '补充说明',
                            hintText: '例如：先做最不费劲的那一步，把节奏带起来',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '执行步骤',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: addTask,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('加一步'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (
                          var index = 0;
                          index < taskDrafts.length;
                          index++
                        ) ...[
                          KeyedSubtree(
                            key: ValueKey(taskDrafts[index].id),
                            child: _PlanTaskEditorCard(
                              index: index + 1,
                              draft: taskDrafts[index],
                              onChanged: () {
                                if (errorText != null) {
                                  setModalState(() {
                                    errorText = null;
                                  });
                                } else {
                                  setModalState(() {});
                                }
                              },
                              onPickDate: () => pickTaskDate(taskDrafts[index]),
                              onPickTime: () => pickTaskTime(taskDrafts[index]),
                              onRemove: taskDrafts.length == 1
                                  ? null
                                  : () {
                                      setModalState(() {
                                        taskDrafts.removeAt(index);
                                      });
                                    },
                            ),
                          ),
                          if (index != taskDrafts.length - 1)
                            const SizedBox(height: 10),
                        ],
                        if (errorText != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            errorText!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  FocusScope.of(context).unfocus();
                                  if (context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                                child: const Text('取消'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: submit,
                                child: const Text('更新计划卡'),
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

    titleController.dispose();
    subtitleController.dispose();
    return result;
  }

  Future<void> _showSessionSheet() async {
    final searchController = TextEditingController();
    var query = '';
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final palette = AppTheme.colorsOf(bottomSheetContext);
            final chatState = ref.read(chatControllerProvider);
            final filteredSessions = _filterSessions(chatState.sessions, query);
            return Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.textPrimary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '聊天会话',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            await ref
                                .read(chatControllerProvider.notifier)
                                .clearCurrentSession();
                            if (!mounted ||
                                !context.mounted ||
                                !bottomSheetContext.mounted) {
                              return;
                            }
                            Navigator.of(bottomSheetContext).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('当前会话已清空')),
                            );
                          },
                          tooltip: '清空当前会话',
                          icon: const Icon(Icons.delete_sweep_outlined),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            await ref
                                .read(chatControllerProvider.notifier)
                                .createSession();
                            if (!mounted || !bottomSheetContext.mounted) {
                              return;
                            }
                            Navigator.of(bottomSheetContext).pop();
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('新建'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: searchController,
                      onChanged: (value) {
                        setModalState(() {
                          query = value.trim();
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: '搜索会话',
                        hintText: '按标题或最近内容查找',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SessionStatBadge(
                          label: '共 ${chatState.sessions.length} 个会话',
                        ),
                        _SessionStatBadge(
                          label: '显示 ${filteredSessions.length} 个',
                        ),
                        _SessionStatBadge(
                          label:
                              '当前 ${_messageCountLabel(chatState.messages.length)}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (filteredSessions.isEmpty)
                      _SessionSheetEmptyState(query: query)
                    else
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight:
                              MediaQuery.of(bottomSheetContext).size.height *
                              0.55,
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: filteredSessions.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final session = filteredSessions[index];
                            return _ChatSessionTile(
                              session: session,
                              selected:
                                  session.id == chatState.currentSessionId,
                              onTap: () async {
                                await ref
                                    .read(chatControllerProvider.notifier)
                                    .switchSession(session.id);
                                if (!mounted || !bottomSheetContext.mounted) {
                                  return;
                                }
                                Navigator.of(bottomSheetContext).pop();
                              },
                              onRename: () => _showRenameSessionDialog(session),
                              onDelete: chatState.sessions.length == 1
                                  ? null
                                  : () async {
                                      await ref
                                          .read(chatControllerProvider.notifier)
                                          .deleteSession(session.id);
                                      if (!mounted ||
                                          !bottomSheetContext.mounted) {
                                        return;
                                      }
                                      Navigator.of(bottomSheetContext).pop();
                                    },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    searchController.dispose();
  }

  Future<void> _showRenameSessionDialog(ChatSessionSummary session) async {
    final controller = TextEditingController(text: session.title);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('重命名会话'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: '会话名称'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                final title = controller.text.trim();
                if (title.isEmpty) {
                  return;
                }
                await ref
                    .read(chatControllerProvider.notifier)
                    .renameSession(sessionId: session.id, title: title);
                if (!mounted || !dialogContext.mounted) {
                  return;
                }
                Navigator.of(dialogContext).pop();
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    controller.dispose();
  }
}

enum _ChatMenuAction { diary, plan, memory }

enum _MessageAction { memory, diary, plan }

class _MessageActionTile extends StatelessWidget {
  const _MessageActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: palette.textPrimary),
      ),
      title: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: palette.textPrimary.withValues(alpha: 0.66),
        ),
      ),
      onTap: onTap,
    );
  }
}

class _PlanTaskEditorCard extends StatelessWidget {
  const _PlanTaskEditorCard({
    required this.index,
    required this.draft,
    required this.onChanged,
    required this.onPickDate,
    required this.onPickTime,
    required this.onRemove,
  });

  final int index;
  final _EditablePlanTaskDraft draft;
  final VoidCallback onChanged;
  final VoidCallback onPickDate;
  final VoidCallback onPickTime;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '步骤 $index',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (onRemove != null)
                IconButton(
                  onPressed: onRemove,
                  tooltip: '删除这一步',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
            ],
          ),
          TextFormField(
            initialValue: draft.title,
            decoration: const InputDecoration(
              labelText: '步骤内容',
              hintText: '例如：先把要点列出来',
            ),
            onChanged: (value) {
              draft.title = value;
              onChanged();
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onPickDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(fullDateLabel(draft.scheduledTime)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onPickTime,
                  icon: const Icon(Icons.schedule_rounded, size: 16),
                  label: Text(_messageTimeLabel(draft.scheduledTime)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConversationOverviewCard extends StatelessWidget {
  const _ConversationOverviewCard({
    required this.session,
    required this.currentMode,
    required this.latestTopic,
    required this.isResponding,
    this.compact = false,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final ChatSessionSummary session;
  final ChatMode currentMode;
  final String latestTopic;
  final bool isResponding;
  final bool compact;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final topicText = latestTopic.isEmpty && session.messageCount > 1
        ? session.preview.trim()
        : latestTopic;
    final summary = topicText.isEmpty
        ? '这段聊天现在还是空的，你可以从一句很小的话开始。'
        : '最近主要围绕“$topicText”在聊，继续接着说就行。';

    final cardChild = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '这段聊天里',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary.withValues(alpha: 0.72),
                ),
              ),
            ),
            _SessionStatBadge(label: currentMode.label),
            const SizedBox(width: 6),
            Icon(
              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: compact ? 16 : 18,
              color: palette.textPrimary.withValues(alpha: 0.56),
            ),
          ],
        ),
        SizedBox(height: compact ? 6 : 8),
        Text(
          summary,
          maxLines: expanded ? 3 : 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            height: 1.4,
            fontSize: compact ? 11.8 : null,
          ),
        ),
        if (expanded) ...[
          SizedBox(height: compact ? 8 : 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SessionStatBadge(label: _sessionMetaLabel(session.updatedAt)),
              _SessionStatBadge(label: isResponding ? '回复中' : '可继续聊'),
            ],
          ),
        ],
      ],
    );

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onToggleExpanded,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 11 : 16,
          ),
          child: cardChild,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.highlighted});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final backgroundColor = highlighted
        ? palette.primary.withValues(alpha: 0.16)
        : palette.background;
    final textColor = highlighted
        ? palette.primary
        : palette.textPrimary.withValues(alpha: 0.66);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ReplyingBanner extends StatelessWidget {
  const _ReplyingBanner();

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(palette.primary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '正在整理这次回复，会按你当前选择的模式接着聊。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.textPrimary.withValues(alpha: 0.72),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatDateDivider extends StatelessWidget {
  const _ChatDateDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Row(
      children: [
        Expanded(
          child: Divider(
            color: palette.textPrimary.withValues(alpha: 0.08),
            height: 1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textPrimary.withValues(alpha: 0.5),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Divider(
            color: palette.textPrimary.withValues(alpha: 0.08),
            height: 1,
          ),
        ),
      ],
    );
  }
}

class _SessionSheetEmptyState extends StatelessWidget {
  const _SessionSheetEmptyState({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        query.isEmpty ? '现在还没有聊天会话。' : '没有找到和“$query”相关的会话。',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
      ),
    );
  }
}

class _SessionStatBadge extends StatelessWidget {
  const _SessionStatBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: palette.textPrimary.withValues(alpha: 0.74),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ChatSessionTile extends StatelessWidget {
  const _ChatSessionTile({
    required this.session,
    required this.selected,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final ChatSessionSummary session;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final Future<void> Function()? onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? palette.primary.withValues(alpha: 0.1)
              : palette.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? palette.primary.withValues(alpha: 0.24)
                : Colors.transparent,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _sessionMetaLabel(session.updatedAt),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: palette.textPrimary.withValues(alpha: 0.56),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _SessionStatBadge(
                        label: _messageCountLabel(session.messageCount),
                      ),
                      if (selected) const _SessionStatBadge(label: '当前会话'),
                    ],
                  ),
                  if (session.preview.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      session.preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textPrimary.withValues(alpha: 0.68),
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            PopupMenuButton<_SessionMenuAction>(
              onSelected: (action) async {
                switch (action) {
                  case _SessionMenuAction.rename:
                    onRename();
                    break;
                  case _SessionMenuAction.delete:
                    await onDelete?.call();
                    break;
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: _SessionMenuAction.rename,
                  child: Text('重命名'),
                ),
                if (onDelete != null)
                  const PopupMenuItem(
                    value: _SessionMenuAction.delete,
                    child: Text('删除'),
                  ),
              ],
              icon: const Icon(Icons.more_horiz_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SessionMenuAction { rename, delete }

class _EditablePlanTaskDraft {
  _EditablePlanTaskDraft({
    required this.id,
    required this.title,
    required this.scheduledTime,
  });

  final String id;
  String title;
  DateTime scheduledTime;
}

String _sessionMetaLabel(DateTime updatedAt) {
  final hour = updatedAt.hour.toString().padLeft(2, '0');
  final minute = updatedAt.minute.toString().padLeft(2, '0');
  if (isSameDay(updatedAt, AppClock.today)) {
    return '今天 $hour:$minute';
  }
  return '${dayLabel(updatedAt)} $hour:$minute';
}

String _messageCountLabel(int count) {
  return '$count 条消息';
}

String _messageTimeLabel(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String _chatDateLabel(DateTime date) {
  if (isSameDay(date, AppClock.today)) {
    return '今天';
  }
  if (isSameDay(date, AppClock.today.subtract(const Duration(days: 1)))) {
    return '昨天';
  }
  return fullDateLabel(date);
}

String _latestUserTopic(List<Message> messages) {
  for (final message in messages.reversed) {
    if (!message.isUser) {
      continue;
    }
    final content = message.content.trim();
    if (content.isEmpty) {
      continue;
    }
    return _truncateText(content, 16);
  }
  return '';
}

List<ChatSessionSummary> _filterSessions(
  List<ChatSessionSummary> sessions,
  String query,
) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) {
    return sessions;
  }
  return sessions.where((session) {
    final title = session.title.toLowerCase();
    final preview = session.preview.toLowerCase();
    return title.contains(normalized) || preview.contains(normalized);
  }).toList();
}

String _truncateText(String text, int maxLength) {
  if (text.length <= maxLength) {
    return text;
  }
  return '${text.substring(0, maxLength)}...';
}

DateTime _parsePlanTaskTimeLabel(String label) {
  final normalized = label.trim();
  if (normalized.isEmpty) {
    return AppClock.atTime(hour: 19);
  }

  final iso = normalized.replaceFirst(' ', 'T');
  try {
    final parsed = DateTime.parse(iso);
    return DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
    );
  } catch (_) {
    return AppClock.atTime(hour: 19);
  }
}

String _formatPlanTaskTime(DateTime dateTime) {
  final year = dateTime.year.toString().padLeft(4, '0');
  final month = dateTime.month.toString().padLeft(2, '0');
  final day = dateTime.day.toString().padLeft(2, '0');
  final hour = dateTime.hour.toString().padLeft(2, '0');
  final minute = dateTime.minute.toString().padLeft(2, '0');
  return '$year-$month-$day $hour:$minute';
}
