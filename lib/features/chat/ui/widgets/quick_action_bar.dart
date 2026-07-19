/// 聊天快捷操作栏，用来触发记日记、拆计划等轻量动作。
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../domain/chat_mode.dart';

class QuickActionBar extends StatelessWidget {
  const QuickActionBar({
    super.key,
    required this.selectedMode,
    required this.onModeSelected,
  });

  final ChatMode selectedMode;
  final ValueChanged<ChatMode> onModeSelected;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _ModeChip(
            label: '随便聊聊',
            icon: Icons.favorite_border_rounded,
            selected: selectedMode == ChatMode.normal,
            palette: palette,
            onTap: () => onModeSelected(ChatMode.normal),
          ),
          const SizedBox(width: 10),
          _ModeChip(
            label: '记今天',
            icon: Icons.menu_book_rounded,
            selected: selectedMode == ChatMode.diary,
            palette: palette,
            onTap: () => onModeSelected(ChatMode.diary),
          ),
          const SizedBox(width: 10),
          _ModeChip(
            label: '定计划',
            icon: Icons.event_note_rounded,
            selected: selectedMode == ChatMode.plan,
            palette: palette,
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
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final AppThemePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.primary.withOpacity(0.18) : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: palette.textPrimary),
            const SizedBox(width: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
