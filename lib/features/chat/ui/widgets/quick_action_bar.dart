// 聊天快捷操作栏，用来触发记日记、拆计划等轻量动作。
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../domain/chat_mode.dart';

class QuickActionBar extends StatelessWidget {
  const QuickActionBar({
    super.key,
    required this.selectedMode,
    required this.onModeSelected,
    this.compact = false,
  });

  final ChatMode selectedMode;
  final ValueChanged<ChatMode> onModeSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
      child: Row(
        children: [
          _ModeChip(
            label: '随便聊聊',
            icon: Icons.favorite_border_rounded,
            selected: selectedMode == ChatMode.normal,
            palette: palette,
            compact: compact,
            onTap: () => onModeSelected(ChatMode.normal),
          ),
          SizedBox(width: compact ? 8 : 10),
          _ModeChip(
            label: '记今天',
            icon: Icons.menu_book_rounded,
            selected: selectedMode == ChatMode.diary,
            palette: palette,
            compact: compact,
            onTap: () => onModeSelected(ChatMode.diary),
          ),
          SizedBox(width: compact ? 8 : 10),
          _ModeChip(
            label: '定计划',
            icon: Icons.event_note_rounded,
            selected: selectedMode == ChatMode.plan,
            palette: palette,
            compact: compact,
            onTap: () => onModeSelected(ChatMode.plan),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.palette,
    required this.compact,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final AppThemePalette palette;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 7 : 10,
        ),
        decoration: BoxDecoration(
          color: selected
              ? palette.primary.withValues(alpha: 0.18)
              : Colors.white,
          borderRadius: BorderRadius.circular(compact ? 12 : 16),
        ),
        child: Row(
          children: [
            Icon(icon, size: compact ? 16 : 18, color: palette.textPrimary),
            SizedBox(width: compact ? 6 : 8),
            Text(
              label,
              style:
                  (compact
                          ? Theme.of(context).textTheme.bodySmall
                          : Theme.of(context).textTheme.bodyMedium)
                      ?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: compact ? 12 : null,
                      ),
            ),
          ],
        ),
      ),
    );
  }
}
