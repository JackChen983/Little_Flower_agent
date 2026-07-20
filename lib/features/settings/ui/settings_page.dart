/// “我的”页面：集中展示陪伴设置、主题风格、记忆和本地数据管理。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../chat/application/chat_controller.dart';
import '../../diary/application/diary_controller.dart';
import '../../plan/application/plan_controller.dart';
import '../../plan/domain/plan_item.dart';
import '../application/settings_provider.dart';
import '../domain/settings_overview.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _companionNameController = TextEditingController();
  final _userDisplayNameController = TextEditingController();
  final _apiBaseUrlController = TextEditingController();
  final _quietHoursStartController = TextEditingController();
  final _quietHoursEndController = TextEditingController();

  String? _lastHydratedProfileKey;

  @override
  void dispose() {
    _companionNameController.dispose();
    _userDisplayNameController.dispose();
    _apiBaseUrlController.dispose();
    _quietHoursStartController.dispose();
    _quietHoursEndController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final planState = ref.watch(planControllerProvider);

    return settingsAsync.when(
      loading: () => const SafeArea(
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('设置加载失败：$error'),
          ),
        ),
      ),
      data: (overview) {
        final palette = AppTheme.colorsOf(context);
        _hydrateControllers(overview.profile);
        final sortedMemories = _sortedMemories(overview.memories);
        final activeReminderCount = planState.items
            .where((item) => !item.isDone && item.notifyEnabled)
            .length;
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '我的',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              _ProfileSummaryCard(
                profile: overview.profile,
                memoryCount: overview.memories.length,
                activeReminderCount: activeReminderCount,
              ),
              const SizedBox(height: 12),
              _MoodOverviewCard(overview: overview),
              const SizedBox(height: 16),
              _ProfileCard(
                companionNameController: _companionNameController,
                userDisplayNameController: _userDisplayNameController,
                energyLevel: overview.profile.energyLevel,
                sensitivityLevel: overview.profile.sensitivityLevel,
                onCompanionNameChanged: (value) {
                  _saveProfile(overview.profile.copyWith(companionName: value.trim()));
                },
                onUserDisplayNameChanged: (value) {
                  _saveProfile(overview.profile.copyWith(userDisplayName: value.trim()));
                },
                onEnergyChanged: (value) {
                  _saveProfile(overview.profile.copyWith(energyLevel: value));
                },
                onSensitivityChanged: (value) {
                  _saveProfile(overview.profile.copyWith(sensitivityLevel: value));
                },
              ),
              const SizedBox(height: 12),
              _ThemeStyleCard(
                selectedStyle: AppThemeStyle.fromKey(overview.profile.themeStyleKey),
                onSelected: (style) {
                  _saveProfile(overview.profile.copyWith(themeStyleKey: style.key));
                },
              ),
              const SizedBox(height: 12),
              _NotificationCard(
                profile: overview.profile,
                onNotificationsChanged: (value) {
                  _saveProfile(overview.profile.copyWith(notificationsEnabled: value));
                },
                onQuietHoursChanged: (value) {
                  _saveProfile(overview.profile.copyWith(quietHoursEnabled: value));
                },
                onQuietHoursStartPressed: () {
                  _pickQuietHour(
                    initialValue: overview.profile.quietHoursStart,
                    onSelected: (value) {
                      _quietHoursStartController.text = value;
                      _saveProfile(overview.profile.copyWith(quietHoursStart: value));
                    },
                  );
                },
                onQuietHoursEndPressed: () {
                  _pickQuietHour(
                    initialValue: overview.profile.quietHoursEnd,
                    onSelected: (value) {
                      _quietHoursEndController.text = value;
                      _saveProfile(overview.profile.copyWith(quietHoursEnd: value));
                    },
                  );
                },
              ),
              const SizedBox(height: 12),
              _ReminderOverviewCard(
                profile: overview.profile,
                items: planState.items,
              ),
              const SizedBox(height: 12),
              _SystemCard(
                profile: overview.profile,
                memoryCount: overview.memories.length,
                apiBaseUrlController: _apiBaseUrlController,
                onApiBaseUrlChanged: (value) {
                  _saveProfile(overview.profile.copyWith(apiBaseUrl: value.trim()));
                },
              ),
              const SizedBox(height: 12),
              _MemoryCard(
                memories: sortedMemories,
                onCreate: () async {
                  final summary = await _showMemoryEditorDialog(
                    title: '新建记忆',
                    initialValue: '',
                    hintText: '例如：你更喜欢先被安静接住，再谈解决办法',
                  );
                  if (summary == null) {
                    return;
                  }
                  final result = await ref
                      .read(settingsControllerProvider.notifier)
                      .createMemory(summary: summary);
                  if (!mounted || result == null) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result.created ? '已新增一条记忆' : '这条记忆已经存在了'),
                    ),
                  );
                },
                onEdit: (memory) async {
                  final summary = await _showMemoryEditorDialog(
                    title: '编辑记忆',
                    initialValue: memory.summary,
                    hintText: '例如：你更喜欢被温柔提醒',
                  );
                  if (summary == null) {
                    return;
                  }
                  final updated = memory.copyWith(summary: summary);
                  await ref.read(settingsControllerProvider.notifier).updateMemory(updated);
                  if (!mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('记忆内容已更新')),
                  );
                },
                onTogglePinned: (memory) async {
                  final updated = memory.copyWith(isPinned: !memory.isPinned);
                  await ref.read(settingsControllerProvider.notifier).updateMemory(updated);
                  if (!mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(updated.isPinned ? '已置顶这条记忆' : '已取消置顶'),
                    ),
                  );
                },
                onToggleReply: (memory) async {
                  final updated = memory.copyWith(useInReply: !memory.useInReply);
                  await ref.read(settingsControllerProvider.notifier).updateMemory(updated);
                  if (!mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(updated.useInReply ? '这条记忆会继续参与回复' : '这条记忆已暂停参与回复'),
                    ),
                  );
                },
                onDelete: (memory) async {
                  await ref
                      .read(settingsControllerProvider.notifier)
                      .deleteMemory(memory.id);
                  if (!mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已删除记忆：${memory.summary}')),
                  );
                },
              ),
              const SizedBox(height: 12),
              _LocalDataCard(
                onRestoreDefaults: _restoreDefaultProfile,
                onClearMemories: _clearAllMemories,
                onResetDemoData: _resetDemoData,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  await _saveProfile(
                    overview.profile.copyWith(
                      companionName: _companionNameController.text.trim(),
                      userDisplayName: _userDisplayNameController.text.trim(),
                      apiBaseUrl: _apiBaseUrlController.text.trim(),
                      quietHoursStart: _quietHoursStartController.text.trim(),
                      quietHoursEnd: _quietHoursEndController.text.trim(),
                    ),
                  );
                  if (!mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('设置已保存到本地')),
                  );
                },
                icon: const Icon(Icons.save_rounded),
                label: const Text('保存设置'),
              ),
              SizedBox(height: palette.background == palette.surface ? 16 : 20),
            ],
          ),
        );
      },
    );
  }

  void _hydrateControllers(CompanionProfile profile) {
    final profileKey = [
      profile.companionName,
      profile.userDisplayName,
      profile.themeStyleKey,
      profile.apiBaseUrl,
      profile.quietHoursStart,
      profile.quietHoursEnd,
    ].join('|');

    if (_lastHydratedProfileKey == profileKey) {
      return;
    }
    _lastHydratedProfileKey = profileKey;
    _companionNameController.text = profile.companionName;
    _userDisplayNameController.text = profile.userDisplayName;
    _apiBaseUrlController.text = profile.apiBaseUrl;
    _quietHoursStartController.text = profile.quietHoursStart;
    _quietHoursEndController.text = profile.quietHoursEnd;
  }

  Future<void> _saveProfile(CompanionProfile profile) async {
    await ref.read(settingsControllerProvider.notifier).saveProfile(profile);
    await ref.read(planControllerProvider.notifier).refreshRemindersFromSettings();
  }

  Future<void> _restoreDefaultProfile() async {
    final confirmed = await _confirmDataAction(
      title: '恢复默认设置',
      content: '会恢复陪伴名字、称呼、风格、提醒与接口地址，但不会删掉记忆和聊天记录。',
      confirmLabel: '恢复默认',
    );
    if (confirmed != true) {
      return;
    }

    await ref.read(settingsControllerProvider.notifier).restoreDefaultProfile();
    await ref.read(planControllerProvider.notifier).refreshRemindersFromSettings();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已恢复默认设置')),
    );
  }

  Future<void> _clearAllMemories() async {
    final confirmed = await _confirmDataAction(
      title: '清空本地记忆',
      content: '会清空当前本地记忆列表，之后新的聊天和日记仍然可以重新生成记忆。',
      confirmLabel: '清空记忆',
    );
    if (confirmed != true) {
      return;
    }

    await ref.read(settingsControllerProvider.notifier).clearAllMemories();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('本地记忆已清空')),
    );
  }

  Future<void> _resetDemoData() async {
    final confirmed = await _confirmDataAction(
      title: '重置演示数据',
      content: '会清空本地设置、聊天会话、计划、日记和记忆，然后恢复成默认演示数据。',
      confirmLabel: '重置数据',
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }

    await ref.read(settingsControllerProvider.notifier).resetDemoData();
    ref.invalidate(chatRepositoryProvider);
    ref.invalidate(chatControllerProvider);
    ref.invalidate(diaryRepositoryProvider);
    ref.invalidate(diaryControllerProvider);
    ref.invalidate(planRepositoryProvider);
    ref.invalidate(planControllerProvider);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('演示数据已重置')),
    );
  }

  Future<void> _pickQuietHour({
    required String initialValue,
    required ValueChanged<String> onSelected,
  }) async {
    final parsed = _parseTimeText(initialValue) ?? const TimeOfDay(hour: 23, minute: 30);
    final picked = await showTimePicker(
      context: context,
      initialTime: parsed,
    );
    if (picked == null) {
      return;
    }
    onSelected(_formatTimeOfDay(picked));
  }

  Future<bool?> _confirmDataAction({
    required String title,
    required String content,
    required String confirmLabel,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD96B5F),
                    )
                  : null,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
  }

  Future<String?> _showMemoryEditorDialog({
    required String title,
    required String initialValue,
    required String hintText,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            maxLines: 4,
            autofocus: true,
            decoration: InputDecoration(
              labelText: '记忆内容',
              hintText: hintText,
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
}

class _MoodOverviewCard extends StatelessWidget {
  const _MoodOverviewCard({required this.overview});

  final SettingsOverview overview;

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
          Text(
            '这个月的心情',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final point in overview.moodPoints)
                _MoodBar(height: 26 + point.score * 12),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            overview.monthlyRecap,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _ProfileSummaryCard extends StatelessWidget {
  const _ProfileSummaryCard({
    required this.profile,
    required this.memoryCount,
    required this.activeReminderCount,
  });

  final CompanionProfile profile;
  final int memoryCount;
  final int activeReminderCount;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final style = AppThemeStyle.fromKey(profile.themeStyleKey);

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
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: palette.primary.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.self_improvement_rounded,
                  color: palette.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${profile.companionName} 正在陪伴 ${profile.userDisplayName}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '当前已经支持真实后端对话，接口地址和陪伴配置都会直接影响聊天效果。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: palette.textPrimary.withOpacity(0.7),
                            height: 1.4,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MemoryMetaBadge(label: '风格 ${style.label}'),
              _MemoryMetaBadge(label: '记忆 $memoryCount 条'),
              _MemoryMetaBadge(label: '提醒 $activeReminderCount 条'),
              const _MemoryMetaBadge(label: '数据模式 后端优先'),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.companionNameController,
    required this.userDisplayNameController,
    required this.energyLevel,
    required this.sensitivityLevel,
    required this.onCompanionNameChanged,
    required this.onUserDisplayNameChanged,
    required this.onEnergyChanged,
    required this.onSensitivityChanged,
  });

  final TextEditingController companionNameController;
  final TextEditingController userDisplayNameController;
  final double energyLevel;
  final double sensitivityLevel;
  final ValueChanged<String> onCompanionNameChanged;
  final ValueChanged<String> onUserDisplayNameChanged;
  final ValueChanged<double> onEnergyChanged;
  final ValueChanged<double> onSensitivityChanged;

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
          Text(
            '陪伴偏好',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: companionNameController,
            decoration: const InputDecoration(
              labelText: '陪伴者名字',
              hintText: '例如：晚风',
            ),
            onSubmitted: onCompanionNameChanged,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: userDisplayNameController,
            decoration: const InputDecoration(
              labelText: '它怎么称呼你',
              hintText: '例如：阿宁',
            ),
            onSubmitted: onUserDisplayNameChanged,
          ),
          const SizedBox(height: 18),
          _SliderRow(
            label: '安静 ↔ 活泼',
            value: energyLevel,
            onChanged: onEnergyChanged,
          ),
          const SizedBox(height: 10),
          _SliderRow(
            label: '理性 ↔ 感性',
            value: sensitivityLevel,
            onChanged: onSensitivityChanged,
          ),
        ],
      ),
    );
  }
}

class _ThemeStyleCard extends StatelessWidget {
  const _ThemeStyleCard({
    required this.selectedStyle,
    required this.onSelected,
  });

  final AppThemeStyle selectedStyle;
  final ValueChanged<AppThemeStyle> onSelected;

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
          Text(
            '界面风格',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            '试试不同气质的配色，陪伴感会很不一样。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.7),
                ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final style in AppThemeStyle.values)
                _ThemeOptionTile(
                  style: style,
                  selected: style == selectedStyle,
                  onTap: () => onSelected(style),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AppThemeStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final preview = style.palette;
    return InkWell(
      onTap: () {
        onTap();
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? preview.primary.withOpacity(0.14) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? preview.primary
                : palette.textPrimary.withOpacity(0.08),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _ThemeSwatch(color: preview.primary),
                const SizedBox(width: 6),
                _ThemeSwatch(color: preview.secondary),
                const SizedBox(width: 6),
                _ThemeSwatch(color: preview.userBubble),
                const Spacer(),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: preview.primary,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              style.label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              style.description,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textPrimary.withOpacity(0.68),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.profile,
    required this.onNotificationsChanged,
    required this.onQuietHoursChanged,
    required this.onQuietHoursStartPressed,
    required this.onQuietHoursEndPressed,
  });

  final CompanionProfile profile;
  final ValueChanged<bool> onNotificationsChanged;
  final ValueChanged<bool> onQuietHoursChanged;
  final VoidCallback onQuietHoursStartPressed;
  final VoidCallback onQuietHoursEndPressed;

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
          Text(
            '通知与免打扰',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('计划提醒'),
            subtitle: const Text('到点轻提醒，不走说教路线'),
            value: profile.notificationsEnabled,
            onChanged: onNotificationsChanged,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('免打扰时段'),
            subtitle: const Text('夜里尽量保持安静'),
            value: profile.quietHoursEnabled,
            onChanged: onQuietHoursChanged,
          ),
          if (profile.quietHoursEnabled) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onQuietHoursStartPressed,
                    icon: const Icon(Icons.bedtime_outlined, size: 18),
                    label: Text('开始 ${profile.quietHoursStart}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onQuietHoursEndPressed,
                    icon: const Icon(Icons.wb_sunny_outlined, size: 18),
                    label: Text('结束 ${profile.quietHoursEnd}'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard({
    required this.profile,
    required this.memoryCount,
    required this.apiBaseUrlController,
    required this.onApiBaseUrlChanged,
  });

  final CompanionProfile profile;
  final int memoryCount;
  final TextEditingController apiBaseUrlController;
  final ValueChanged<String> onApiBaseUrlChanged;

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
          Text(
            '数据与接口',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            '聊天、日记和计划优先连接后端；后端不可用时会保留必要的本地兜底数据。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.7),
                ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: apiBaseUrlController,
            decoration: const InputDecoration(
              labelText: 'API 地址',
              hintText: 'http://127.0.0.1:8001',
            ),
            onSubmitted: onApiBaseUrlChanged,
          ),
          const SizedBox(height: 14),
          const _InfoRow(label: '当前数据模式', value: '后端优先'),
          const SizedBox(height: 8),
          _InfoRow(label: '本地记忆条目', value: '$memoryCount 条'),
          const SizedBox(height: 8),
          _InfoRow(
            label: '当前陪伴者',
            value: '${profile.companionName} 正在陪 ${profile.userDisplayName}',
          ),
        ],
      ),
    );
  }
}

class _ReminderOverviewCard extends StatelessWidget {
  const _ReminderOverviewCard({
    required this.profile,
    required this.items,
  });

  final CompanionProfile profile;
  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final scheduledItems = items
        .where((item) => !item.isDone && item.notifyEnabled)
        .toList()
      ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    final nextItem = scheduledItems.isEmpty ? null : scheduledItems.first;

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
            '提醒概览',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 14),
          _InfoRow(
            label: '总开关',
            value: profile.notificationsEnabled ? '已开启' : '已关闭',
          ),
          const SizedBox(height: 8),
          _InfoRow(
            label: '已启用提醒',
            value: '${scheduledItems.length} 条',
          ),
          const SizedBox(height: 8),
          _InfoRow(
            label: '免打扰',
            value: profile.quietHoursEnabled
                ? '${profile.quietHoursStart} - ${profile.quietHoursEnd}'
                : '未开启',
          ),
          const SizedBox(height: 12),
          Text(
            nextItem == null
                ? '接下来暂时没有待提醒的计划。'
                : '下一条提醒：${nextItem.title} · ${_dateTimeLabel(nextItem.scheduledTime)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({
    required this.memories,
    required this.onCreate,
    required this.onEdit,
    required this.onTogglePinned,
    required this.onToggleReply,
    required this.onDelete,
  });

  final List<CompanionMemory> memories;
  final Future<void> Function() onCreate;
  final Future<void> Function(CompanionMemory memory) onEdit;
  final Future<void> Function(CompanionMemory memory) onTogglePinned;
  final Future<void> Function(CompanionMemory memory) onToggleReply;
  final Future<void> Function(CompanionMemory memory) onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final enabledCount = memories.where((memory) => memory.useInReply).length;
    final pinnedCount = memories.where((memory) => memory.isPinned).length;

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
                  '记忆管理',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              IconButton(
                onPressed: () {
                  onCreate();
                },
                icon: const Icon(Icons.add_rounded),
                tooltip: '新建记忆',
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '看看它记住了什么，也可以调整哪些记忆继续参与回复。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.7),
                ),
          ),
          if (memories.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MemoryMetaBadge(label: '参与回复 $enabledCount 条'),
                _MemoryMetaBadge(label: '已置顶 $pinnedCount 条'),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (memories.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '现在还没有留下本地记忆。',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.textPrimary.withOpacity(0.7),
                    ),
              ),
            )
          else
            for (final memory in memories) ...[
              Dismissible(
                key: ValueKey(memory.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE1D8),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.delete_outline_rounded),
                ),
                onDismissed: (_) {
                  onDelete(memory);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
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
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              memory.isPinned
                                  ? Icons.push_pin_rounded
                                  : Icons.psychology_alt_rounded,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  memory.summary,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        height: 1.45,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    _MemoryMetaBadge(label: memory.source),
                                    if (memory.isPinned)
                                      const _MemoryMetaBadge(label: '置顶中'),
                                    _MemoryMetaBadge(
                                      label: memory.useInReply ? '参与回复' : '已暂停回复',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            onPressed: () {
                              onTogglePinned(memory);
                            },
                            icon: Icon(
                              memory.isPinned
                                  ? Icons.push_pin_rounded
                                  : Icons.push_pin_outlined,
                            ),
                            tooltip: memory.isPinned ? '取消置顶' : '置顶记忆',
                          ),
                          IconButton(
                            onPressed: () {
                              onToggleReply(memory);
                            },
                            icon: Icon(
                              memory.useInReply
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            tooltip: memory.useInReply ? '暂停参与回复' : '恢复参与回复',
                          ),
                          IconButton(
                            onPressed: () {
                              onEdit(memory);
                            },
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: '编辑记忆',
                          ),
                          IconButton(
                            onPressed: () {
                              onDelete(memory);
                            },
                            icon: const Icon(Icons.close_rounded),
                            tooltip: '删除记忆',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _LocalDataCard extends StatelessWidget {
  const _LocalDataCard({
    required this.onRestoreDefaults,
    required this.onClearMemories,
    required this.onResetDemoData,
  });

  final Future<void> Function() onRestoreDefaults;
  final Future<void> Function() onClearMemories;
  final Future<void> Function() onResetDemoData;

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
          Text(
            '本地数据管理',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            '适合反复演示、切换方案或回到默认起点。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.7),
                ),
          ),
          const SizedBox(height: 14),
          _ActionRow(
            icon: Icons.refresh_rounded,
            title: '恢复默认设置',
            subtitle: '仅恢复资料、风格、通知和接口地址',
            onTap: onRestoreDefaults,
          ),
          const SizedBox(height: 10),
          _ActionRow(
            icon: Icons.layers_clear_outlined,
            title: '清空本地记忆',
            subtitle: '保留聊天、日记和计划，只清掉记忆列表',
            onTap: onClearMemories,
          ),
          const SizedBox(height: 10),
          _ActionRow(
            icon: Icons.restart_alt_rounded,
            title: '重置演示数据',
            subtitle: '恢复整套默认聊天、计划、日记和记忆',
            onTap: onResetDemoData,
            destructive: true,
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function() onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final accentColor = destructive ? const Color(0xFFD96B5F) : palette.textPrimary;

    return InkWell(
      onTap: () {
        onTap();
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: destructive
                    ? const Color(0xFFFFE3DD)
                    : Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: accentColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.textPrimary.withOpacity(0.68),
                          height: 1.35,
                        ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.textPrimary.withOpacity(0.45),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemoryMetaBadge extends StatelessWidget {
  const _MemoryMetaBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textPrimary.withOpacity(0.72),
            ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        Slider(
          value: value,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: palette.textPrimary.withOpacity(0.7),
                ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ],
    );
  }
}

class _MoodBar extends StatelessWidget {
  const _MoodBar({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: palette.primary.withOpacity(0.65),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

String _dateTimeLabel(DateTime time) {
  final month = time.month.toString().padLeft(2, '0');
  final day = time.day.toString().padLeft(2, '0');
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$month/$day $hour:$minute';
}

List<CompanionMemory> _sortedMemories(List<CompanionMemory> memories) {
  final items = [...memories];
  items.sort((a, b) {
    if (a.isPinned != b.isPinned) {
      return a.isPinned ? -1 : 1;
    }
    if (a.useInReply != b.useInReply) {
      return a.useInReply ? -1 : 1;
    }
    return a.id.compareTo(b.id);
  });
  return items;
}

TimeOfDay? _parseTimeText(String value) {
  final parts = value.split(':');
  if (parts.length != 2) {
    return null;
  }
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) {
    return null;
  }
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return null;
  }
  return TimeOfDay(hour: hour, minute: minute);
}

String _formatTimeOfDay(TimeOfDay time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}
