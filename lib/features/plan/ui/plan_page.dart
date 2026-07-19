/// 计划主页面：展示按日期筛选的计划时间线及编辑入口。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/constants/app_clock.dart';
import '../../../core/utils/date_labels.dart';
import '../../chat/application/chat_controller.dart';
import '../../settings/application/settings_provider.dart';
import '../application/plan_controller.dart';
import '../domain/plan_item.dart';

class PlanPage extends ConsumerStatefulWidget {
  const PlanPage({super.key});

  @override
  ConsumerState<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends ConsumerState<PlanPage> {
  _PlanFilter _filter = _PlanFilter.all;
  _PlanSort _sort = _PlanSort.time;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final state = ref.watch(planControllerProvider);
    final profile = ref.watch(companionProfileProvider);
    final companionName = profile?.companionName ?? '陪伴助手';
    final remindersEnabled = profile?.notificationsEnabled ?? true;
    final todayItems = _sortItems(state.todayItems, _sort);
    final filteredTodayItems = _applyFilter(todayItems, _filter);
    final upcomingItems = _sortItems(state.upcomingItems, _sort);
    final doneCount = todayItems.where((item) => item.isDone).length;
    final pendingCount = todayItems.length - doneCount;
    final reminderCount = todayItems.where((item) => item.notifyEnabled).length;
    final completion = todayItems.isEmpty ? 0.0 : doneCount / todayItems.length;
    final pendingItems = todayItems.where((item) => !item.isDone).toList();
    final nextPending = pendingItems.isEmpty ? null : pendingItems.first;
    final completedItems = todayItems.where((item) => item.isDone).toList();
    final selectedDate = state.date;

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
                      _headerTitle(selectedDate),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fullDateLabel(selectedDate),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: palette.textPrimary.withOpacity(0.7),
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _createPlan,
                tooltip: '新增计划',
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _DateNavigatorCard(
            selectedDate: selectedDate,
            onSelectDate: _selectDate,
            onPickDate: _pickDate,
          ),
          const SizedBox(height: 14),
          _PlanSummaryCard(
            title: _summaryTitle(selectedDate),
            emptyText: _emptySummaryText(selectedDate),
            completion: completion,
            doneCount: doneCount,
            pendingCount: pendingCount,
            reminderCount: reminderCount,
            nextPending: nextPending,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(
                  remindersEnabled
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  size: 18,
                  color: palette.textPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    remindersEnabled
                        ? '计划提醒已开启'
                        : '计划提醒已关闭，可在“我的”里重新打开',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _PlanToolbar(
            filter: _filter,
            sort: _sort,
            onFilterChanged: (filter) {
              setState(() {
                _filter = filter;
              });
            },
            onSortChanged: (sort) {
              setState(() {
                _sort = sort;
              });
            },
          ),
          const SizedBox(height: 14),
          if (state.isLoading) ...[
            LinearProgressIndicator(
              minHeight: 3,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 14),
          ],
          if (filteredTodayItems.isEmpty)
            _EmptyPlanState(
              filter: _filter,
              date: selectedDate,
            )
          else
            for (final item in filteredTodayItems) ...[
              _PlanTile(
                item: item,
                remindersEnabled: remindersEnabled,
                onTap: () => _togglePlan(item),
                onToggleReminder: () => _toggleReminder(item),
                onEdit: () => _editPlan(item),
                onDelete: () => _deletePlan(item),
              ),
              const SizedBox(height: 12),
            ],
          if (completedItems.isNotEmpty) ...[
            const SizedBox(height: 10),
            _CompletionRecapCard(
              date: selectedDate,
              items: completedItems,
            ),
          ],
          const SizedBox(height: 22),
          Text(
            '后续安排',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (upcomingItems.isEmpty)
                  Text(
                    '后面几天还没有新的待办，节奏暂时是松的。',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
                  )
                else
                  for (final item in upcomingItems) ...[
                    _UpcomingPlanTile(
                      item: item,
                      companionName: companionName,
                      remindersEnabled: remindersEnabled,
                      onToggleReminder: () => _toggleReminder(item),
                      onEdit: () => _editPlan(item),
                      onDelete: () => _deletePlan(item),
                    ),
                    if (item != upcomingItems.last) const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<PlanItem> _applyFilter(List<PlanItem> items, _PlanFilter filter) {
    return switch (filter) {
      _PlanFilter.all => items,
      _PlanFilter.pending => items.where((item) => !item.isDone).toList(),
      _PlanFilter.done => items.where((item) => item.isDone).toList(),
    };
  }

  List<PlanItem> _sortItems(List<PlanItem> items, _PlanSort sort) {
    final next = [...items];
    next.sort((left, right) {
      switch (sort) {
        case _PlanSort.time:
          if (left.isDone != right.isDone) {
            return left.isDone ? 1 : -1;
          }
          return left.scheduledTime.compareTo(right.scheduledTime);
        case _PlanSort.priority:
          if (left.isDone != right.isDone) {
            return left.isDone ? 1 : -1;
          }
          if (left.priority != right.priority) {
            return left.priority.compareTo(right.priority);
          }
          return left.scheduledTime.compareTo(right.scheduledTime);
      }
    });
    return next;
  }

  void _selectDate(DateTime date) {
    ref.read(planControllerProvider.notifier).selectDate(date);
    setState(() {
      _filter = _PlanFilter.all;
    });
  }

  Future<void> _pickDate() async {
    final currentDate = ref.read(planControllerProvider).date;
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: AppClock.today,
      lastDate: DateTime(2027, 12, 31),
    );
    if (picked == null) {
      return;
    }
    _selectDate(picked);
  }

  Future<void> _togglePlan(PlanItem item) async {
    final wasDone = item.isDone;
    try {
      await ref.read(planControllerProvider.notifier).togglePlan(item.id);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      return;
    }
    if (!mounted || wasDone) {
      return;
    }
    await ref.read(chatControllerProvider.notifier).addPlanCompletionFeedback(item);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已完成，聊天里也记下了这次进展')),
    );
  }

  Future<void> _toggleReminder(PlanItem item) async {
    final remindersEnabled =
        ref.read(companionProfileProvider)?.notificationsEnabled ?? true;
    if (!remindersEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先去“我的”里打开计划提醒开关')),
      );
      return;
    }

    final nextEnabled = !item.notifyEnabled;
    try {
      await ref.read(planControllerProvider.notifier).toggleReminder(item.id);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      return;
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(nextEnabled ? '已开启这条提醒' : '已关闭这条提醒')),
    );
  }

  Future<void> _createPlan() async {
    final draft = await _showPlanEditor();
    if (draft == null) {
      return;
    }
    try {
      await ref.read(planControllerProvider.notifier).createPlan(draft);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      return;
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('新计划已经加进来了')),
    );
  }

  Future<void> _editPlan(PlanItem item) async {
    final draft = await _showPlanEditor(item: item);
    if (draft == null) {
      return;
    }
    try {
      await ref.read(planControllerProvider.notifier).updatePlan(
            item.copyWith(
              title: draft.title,
              detail: draft.detail,
              scheduledTime: draft.scheduledTime,
              priority: draft.priority,
              notifyEnabled: draft.notifyEnabled,
            ),
          );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      return;
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('这条计划已经更新')),
    );
  }

  Future<void> _deletePlan(PlanItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('删除计划'),
          content: Text('确认删除“${item.title}”吗？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) {
      return;
    }
    try {
      await ref.read(planControllerProvider.notifier).deletePlan(item.id);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      return;
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('这条计划已经删除')),
    );
  }

  Future<PlanDraft?> _showPlanEditor({PlanItem? item}) async {
    final titleController = TextEditingController(text: item?.title ?? '');
    final detailController = TextEditingController(text: item?.detail ?? '');
    final selectedBaseDate = ref.read(planControllerProvider).date;
    final initialDate = item?.scheduledTime ??
        DateTime(
          selectedBaseDate.year,
          selectedBaseDate.month,
          selectedBaseDate.day,
          19,
        );
    var selectedDate = DateTime(initialDate.year, initialDate.month, initialDate.day);
    var selectedTime = TimeOfDay.fromDateTime(initialDate);
    var priority = item?.priority ?? 2;
    var notifyEnabled = item?.notifyEnabled ?? true;
    String? titleError;

    final result = await showModalBottomSheet<PlanDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        final palette = AppTheme.colorsOf(bottomSheetContext);
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> pickDate() async {
              final picked = await showDatePicker(
                context: context,
                initialDate: selectedDate,
                firstDate: AppClock.today,
                lastDate: DateTime(2027, 12, 31),
              );
              if (picked == null) {
                return;
              }
              setModalState(() {
                selectedDate = picked;
              });
            }

            Future<void> pickTime() async {
              final picked = await showTimePicker(
                context: context,
                initialTime: selectedTime,
              );
              if (picked == null) {
                return;
              }
              setModalState(() {
                selectedTime = picked;
              });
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
                              color: palette.textPrimary.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          item == null ? '新增计划' : '编辑计划',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: titleController,
                          autofocus: true,
                          decoration: InputDecoration(
                            labelText: '计划标题',
                            hintText: '例如：整理下周的待办',
                            errorText: titleError,
                          ),
                          onChanged: (_) {
                            if (titleError != null) {
                              setModalState(() {
                                titleError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: detailController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: '补充说明',
                            hintText: '例如：先列 3 个最重要的事情',
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: pickDate,
                                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                                label: Text(fullDateLabel(selectedDate)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: pickTime,
                                icon: const Icon(Icons.schedule_rounded, size: 16),
                                label: Text(selectedTime.format(context)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '优先级',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final value in [1, 2, 3])
                              ChoiceChip(
                                label: Text(_priorityLabel(value)),
                                selected: priority == value,
                                onSelected: (_) {
                                  setModalState(() {
                                    priority = value;
                                  });
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('为这条计划保留提醒'),
                          value: notifyEnabled,
                          onChanged: (value) {
                            setModalState(() {
                              notifyEnabled = value;
                            });
                          },
                        ),
                        const SizedBox(height: 8),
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
                                  final title = titleController.text.trim();
                                  if (title.isEmpty) {
                                    setModalState(() {
                                      titleError = '先写一个标题';
                                    });
                                    return;
                                  }
                                  final scheduledTime = DateTime(
                                    selectedDate.year,
                                    selectedDate.month,
                                    selectedDate.day,
                                    selectedTime.hour,
                                    selectedTime.minute,
                                  );
                                  Navigator.of(context).pop(
                                    PlanDraft(
                                      title: title,
                                      detail: detailController.text.trim().isEmpty
                                          ? null
                                          : detailController.text.trim(),
                                      scheduledTime: scheduledTime,
                                      priority: priority,
                                      notifyEnabled: notifyEnabled,
                                    ),
                                  );
                                },
                                child: Text(item == null ? '创建' : '保存'),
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
    detailController.dispose();
    return result;
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$error')),
    );
  }
}

class _PlanSummaryCard extends StatelessWidget {
  const _PlanSummaryCard({
    required this.title,
    required this.emptyText,
    required this.completion,
    required this.doneCount,
    required this.pendingCount,
    required this.reminderCount,
    required this.nextPending,
  });

  final String title;
  final String emptyText;
  final double completion;
  final int doneCount;
  final int pendingCount;
  final int reminderCount;
  final PlanItem? nextPending;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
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
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Text(
                '${(completion * 100).round()}%',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: palette.primary,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: completion,
              minHeight: 10,
              backgroundColor: palette.background,
              valueColor: AlwaysStoppedAnimation<Color>(palette.primary),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PlanMetricChip(label: '完成 $doneCount'),
              _PlanMetricChip(label: '待办 $pendingCount'),
              _PlanMetricChip(label: '提醒 $reminderCount'),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            nextPending == null
                ? emptyText
                : '下一步更适合先做：${nextPending!.title} · ${_timeLabel(nextPending!.scheduledTime)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _DateNavigatorCard extends StatelessWidget {
  const _DateNavigatorCard({
    required this.selectedDate,
    required this.onSelectDate,
    required this.onPickDate,
  });

  final DateTime selectedDate;
  final ValueChanged<DateTime> onSelectDate;
  final Future<void> Function() onPickDate;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final weekDates = _weekDatesAround(selectedDate);
    final weekStart = weekDates.first;
    final weekEnd = weekDates.last;
    final rangeLabel = weekStart.month == weekEnd.month
        ? '${weekStart.month} 月 ${weekStart.day} 日 - ${weekEnd.day} 日'
        : '${weekStart.month} 月 ${weekStart.day} 日 - ${weekEnd.month} 月 ${weekEnd.day} 日';

    return Container(
      padding: const EdgeInsets.all(16),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '本周查看',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rangeLabel,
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
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: weekDates.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final date = weekDates[index];
                final isSelected = isSameDay(date, selectedDate);
                final isToday = isSameDay(date, AppClock.today);
                return _PlanWeekDateChip(
                  date: date,
                  selected: isSelected,
                  isToday: isToday,
                  onTap: () => onSelectDate(date),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: onPickDate,
                icon: const Icon(Icons.event_outlined, size: 16),
                label: const Text('选择其他日期'),
              ),
              const SizedBox(width: 10),
              if (!isSameDay(selectedDate, AppClock.today))
                TextButton(
                  onPressed: () => onSelectDate(AppClock.today),
                  child: const Text('回到今天'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanWeekDateChip extends StatelessWidget {
  const _PlanWeekDateChip({
    required this.date,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final DateTime date;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        width: 66,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.primary : palette.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isToday
                ? palette.primary.withOpacity(selected ? 0.0 : 0.35)
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              weekdayLabel(date),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? Colors.white.withOpacity(0.92)
                        : palette.textPrimary.withOpacity(0.7),
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              '${date.day}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : palette.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              isToday ? '今天' : '${date.month}月',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected
                        ? Colors.white.withOpacity(0.88)
                        : palette.textPrimary.withOpacity(0.58),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanMetricChip extends StatelessWidget {
  const _PlanMetricChip({required this.label});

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
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _PlanToolbar extends StatelessWidget {
  const _PlanToolbar({
    required this.filter,
    required this.sort,
    required this.onFilterChanged,
    required this.onSortChanged,
  });

  final _PlanFilter filter;
  final _PlanSort sort;
  final ValueChanged<_PlanFilter> onFilterChanged;
  final ValueChanged<_PlanSort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Row(
      children: [
        Expanded(
          child: SegmentedButton<_PlanFilter>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _PlanFilter.all, label: Text('全部')),
              ButtonSegment(value: _PlanFilter.pending, label: Text('待完成')),
              ButtonSegment(value: _PlanFilter.done, label: Text('已完成')),
            ],
            selected: {filter},
            style: ButtonStyle(
              backgroundColor: MaterialStateProperty.resolveWith((states) {
                if (states.contains(MaterialState.selected)) {
                  return palette.primary.withOpacity(0.14);
                }
                return palette.surface;
              }),
              foregroundColor: MaterialStateProperty.resolveWith((states) {
                if (states.contains(MaterialState.selected)) {
                  return palette.textPrimary;
                }
                return palette.textPrimary.withOpacity(0.7);
              }),
              side: MaterialStateProperty.all(
                BorderSide(color: palette.textPrimary.withOpacity(0.08)),
              ),
              padding: MaterialStateProperty.all(
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
            onSelectionChanged: (selection) {
              onFilterChanged(selection.first);
            },
          ),
        ),
        const SizedBox(width: 10),
        PopupMenuButton<_PlanSort>(
          tooltip: '排序方式',
          onSelected: onSortChanged,
          itemBuilder: (context) => [
            for (final option in _PlanSort.values)
              PopupMenuItem(
                value: option,
                child: Row(
                  children: [
                    Icon(
                      option == _PlanSort.time
                          ? Icons.schedule_rounded
                          : Icons.flag_rounded,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(option.label),
                  ],
                ),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: palette.textPrimary.withOpacity(0.08),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  sort == _PlanSort.time ? Icons.schedule_rounded : Icons.flag_rounded,
                  size: 18,
                  color: palette.textPrimary.withOpacity(0.72),
                ),
                const SizedBox(width: 6),
                Text(
                  sort.label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CompletionRecapCard extends StatelessWidget {
  const _CompletionRecapCard({
    required this.date,
    required this.items,
  });

  final DateTime date;
  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final ordered = [...items]..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    final previewItems = ordered.take(3).toList();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _completionTitle(date, ordered.length),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            '这一天已经收掉的事情都在这里，回头看会更有实感。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.68),
                ),
          ),
          const SizedBox(height: 12),
          for (final item in previewItems) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: palette.secondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_timeLabel(item.scheduledTime)} · ${_priorityLabel(item.priority)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: palette.textPrimary.withOpacity(0.64),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (item != previewItems.last) const SizedBox(height: 10),
          ],
          if (ordered.length > previewItems.length) ...[
            const SizedBox(height: 10),
            Text(
              '还有 ${ordered.length - previewItems.length} 条已完成计划收在这一天里。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textPrimary.withOpacity(0.66),
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyPlanState extends StatelessWidget {
  const _EmptyPlanState({
    required this.filter,
    required this.date,
  });

  final _PlanFilter filter;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final text = switch (filter) {
      _PlanFilter.all => isSameDay(date, AppClock.today)
          ? '今天还没有计划，点右上角可以先加一条。'
          : '${fullDateLabel(date)} 还没有计划，点右上角可以先加一条。',
      _PlanFilter.pending => isSameDay(date, AppClock.today)
          ? '当前没有待完成项目，今天已经轻下来一点了。'
          : '${fullDateLabel(date)} 当前没有待完成项目。',
      _PlanFilter.done => isSameDay(date, AppClock.today)
          ? '还没有已完成项目，做完一条后这里会亮起来。'
          : '${fullDateLabel(date)} 还没有已完成项目。',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(
            Icons.inbox_rounded,
            color: palette.textPrimary.withOpacity(0.5),
          ),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.item,
    required this.onTap,
    required this.onToggleReminder,
    required this.onEdit,
    required this.onDelete,
    required this.remindersEnabled,
  });

  final PlanItem item;
  final VoidCallback onTap;
  final VoidCallback onToggleReminder;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool remindersEnabled;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    item.isDone
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: item.isDone ? palette.secondary : palette.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            decoration: item.isDone ? TextDecoration.lineThrough : null,
                            color: item.isDone
                                ? palette.textPrimary.withOpacity(0.45)
                                : palette.textPrimary,
                          ),
                    ),
                    if ((item.detail ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.detail!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: palette.textPrimary.withOpacity(0.66),
                              height: 1.45,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              _PlanActionsMenu(
                onEdit: onEdit,
                onDelete: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _PlanInfoChip(
                      icon: Icons.schedule_rounded,
                      label: _timeLabel(item.scheduledTime),
                    ),
                    _PlanInfoChip(
                      icon: Icons.flag_outlined,
                      label: _priorityLabel(item.priority),
                    ),
                    _PlanInfoChip(
                      icon:
                          item.isDone ? Icons.done_all_rounded : Icons.hourglass_bottom_rounded,
                      label: item.isDone ? '已完成' : '待处理',
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onToggleReminder,
                tooltip: remindersEnabled
                    ? (item.notifyEnabled ? '关闭提醒' : '开启提醒')
                    : '计划提醒已关闭',
                icon: Icon(
                  item.notifyEnabled
                      ? Icons.notifications_none_rounded
                      : Icons.notifications_off_outlined,
                  size: 18,
                  color: remindersEnabled
                      ? palette.textPrimary.withOpacity(0.65)
                      : palette.textPrimary.withOpacity(0.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UpcomingPlanTile extends StatelessWidget {
  const _UpcomingPlanTile({
    required this.item,
    required this.companionName,
    required this.remindersEnabled,
    required this.onToggleReminder,
    required this.onEdit,
    required this.onDelete,
  });

  final PlanItem item;
  final String companionName;
  final bool remindersEnabled;
  final VoidCallback onToggleReminder;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${weekdayLabel(item.scheduledTime)} · ${item.title}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    if ((item.detail ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.detail!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: palette.textPrimary.withOpacity(0.66),
                              height: 1.45,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              _PlanActionsMenu(
                onEdit: onEdit,
                onDelete: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '约在 ${_timeLabel(item.scheduledTime)}，跟我和$companionName说一声就行，我会继续帮你拆成更轻的待办。',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _PlanInfoChip(
                    icon: Icons.schedule_rounded,
                    label: '${dayLabel(item.scheduledTime)} ${_timeLabel(item.scheduledTime)}',
                  ),
                  _PlanInfoChip(
                    icon: Icons.flag_outlined,
                    label: _priorityLabel(item.priority),
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                onPressed: onToggleReminder,
                tooltip: remindersEnabled
                    ? (item.notifyEnabled ? '关闭提醒' : '开启提醒')
                    : '计划提醒已关闭',
                icon: Icon(
                  item.notifyEnabled
                      ? Icons.notifications_none_rounded
                      : Icons.notifications_off_outlined,
                  size: 18,
                  color: remindersEnabled
                      ? palette.textPrimary.withOpacity(0.65)
                      : palette.textPrimary.withOpacity(0.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanActionsMenu extends StatelessWidget {
  const _PlanActionsMenu({
    required this.onEdit,
    required this.onDelete,
  });

  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_PlanMenuAction>(
      tooltip: '更多操作',
      onSelected: (action) {
        switch (action) {
          case _PlanMenuAction.edit:
            onEdit();
            break;
          case _PlanMenuAction.delete:
            onDelete();
            break;
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _PlanMenuAction.edit,
          child: Text('编辑'),
        ),
        PopupMenuItem(
          value: _PlanMenuAction.delete,
          child: Text('删除'),
        ),
      ],
      icon: const Icon(Icons.more_horiz_rounded),
    );
  }
}

class _PlanInfoChip extends StatelessWidget {
  const _PlanInfoChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: palette.textPrimary.withOpacity(0.72)),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.78),
                ),
          ),
        ],
      ),
    );
  }
}

enum _PlanFilter {
  all,
  pending,
  done,
}

enum _PlanSort {
  time('按时间'),
  priority('按优先级');

  const _PlanSort(this.label);

  final String label;
}

enum _PlanMenuAction {
  edit,
  delete,
}

String _headerTitle(DateTime date) {
  if (isSameDay(date, AppClock.today)) {
    return '今日计划';
  }
  if (isSameDay(date, AppClock.today.add(const Duration(days: 1)))) {
    return '明日计划';
  }
  return '计划安排';
}

String _summaryTitle(DateTime date) {
  if (isSameDay(date, AppClock.today)) {
    return '今天的推进感';
  }
  if (isSameDay(date, AppClock.today.add(const Duration(days: 1)))) {
    return '明天的准备度';
  }
  return '这一天的安排感';
}

String _emptySummaryText(DateTime date) {
  if (isSameDay(date, AppClock.today)) {
    return '今天的计划已经清空了，可以安心收尾。';
  }
  if (isSameDay(date, AppClock.today.add(const Duration(days: 1)))) {
    return '明天这一天暂时留白了，可以先把节奏放松一点。';
  }
  return '${fullDateLabel(date)} 目前还没有待处理的计划。';
}

String _completionTitle(DateTime date, int count) {
  if (isSameDay(date, AppClock.today)) {
    return '今天已完成 $count 条';
  }
  if (isSameDay(date, AppClock.today.add(const Duration(days: 1)))) {
    return '明天已完成 $count 条';
  }
  return '${dayLabel(date)} 已完成 $count 条';
}

String _priorityLabel(int priority) {
  return switch (priority) {
    1 => '优先级高',
    2 => '优先级中',
    _ => '优先级低',
  };
}

String _timeLabel(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

List<DateTime> _weekDatesAround(DateTime selectedDate) {
  final normalized = DateTime(
    selectedDate.year,
    selectedDate.month,
    selectedDate.day,
  );
  final start = normalized.subtract(Duration(days: normalized.weekday - 1));
  return List.generate(
    7,
    (index) => DateTime(start.year, start.month, start.day + index),
  );
}
