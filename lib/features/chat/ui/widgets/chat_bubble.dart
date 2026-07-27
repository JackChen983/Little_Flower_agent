// 单条聊天气泡组件，负责区分用户消息、陪伴回复和计划卡消息。
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../domain/message.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.timeLabel,
    this.onAcceptPlan,
    this.onAdjustPlan,
    this.onLongPress,
  });

  final Message message;
  final String timeLabel;
  final VoidCallback? onAcceptPlan;
  final VoidCallback? onAdjustPlan;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compact = screenWidth < 390;
    final isUser = message.isUser;
    final alignment = isUser ? Alignment.centerRight : Alignment.centerLeft;
    final bubbleColor = isUser ? palette.userBubble : palette.assistantBubble;
    final maxBubbleWidth = (screenWidth * (compact ? 0.82 : 0.78))
        .clamp(248.0, 360.0)
        .toDouble();
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(isUser ? 20 : 8),
      bottomRight: Radius.circular(isUser ? 8 : 20),
    );

    return Align(
      alignment: alignment,
      child: Column(
        crossAxisAlignment: isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxBubbleWidth),
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  compact ? 14 : 16,
                  compact ? 12 : 14,
                  compact ? 14 : 16,
                  compact ? 10 : 12,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: borderRadius,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isUser && message.content.isNotEmpty) ...[
                      Text(
                        _labelForMessage(message),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: palette.textPrimary.withValues(alpha: 0.52),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: compact ? 4 : 6),
                    ],
                    if (message.content.isNotEmpty)
                      Text(
                        message.content,
                        style:
                            (compact
                                    ? Theme.of(context).textTheme.bodyMedium
                                    : Theme.of(context).textTheme.bodyLarge)
                                ?.copyWith(height: compact ? 1.5 : 1.58),
                      ),
                    if (message.planCard case final planCard?) ...[
                      if (message.content.isNotEmpty)
                        SizedBox(height: compact ? 10 : 12),
                      _PlanCard(
                        planCard: planCard,
                        compact: compact,
                        onAccept: onAcceptPlan,
                        onAdjust: onAdjustPlan,
                      ),
                    ],
                    if (message.status == MessageStatus.streaming &&
                        message.content.isEmpty) ...[
                      _StreamingHint(
                        label: '正在整理回复',
                        color: palette.textPrimary.withValues(alpha: 0.66),
                      ),
                    ],
                    if (message.status == MessageStatus.failed) ...[
                      const SizedBox(height: 10),
                      Text(
                        '这条回复中途停住了，可以再发一次。',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.textPrimary.withValues(alpha: 0.56),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 4 : 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              timeLabel,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.textPrimary.withValues(alpha: 0.5),
                fontSize: compact ? 11.5 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _labelForMessage(Message message) {
    return switch (message.type) {
      MessageType.chat => '陪你聊聊',
      MessageType.diary => '整理记录',
      MessageType.planCard => '计划建议',
      MessageType.feedback => '陪伴反馈',
    };
  }
}

class _StreamingHint extends StatelessWidget {
  const _StreamingHint({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < 3; index++) ...[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.42 + index * 0.16),
              shape: BoxShape.circle,
            ),
          ),
          if (index != 2) const SizedBox(width: 4),
        ],
        const SizedBox(width: 10),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.planCard,
    required this.compact,
    this.onAccept,
    this.onAdjust,
  });

  final PlanCardData planCard;
  final bool compact;
  final VoidCallback? onAccept;
  final VoidCallback? onAdjust;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            planCard.title,
            style:
                (compact
                        ? Theme.of(context).textTheme.titleSmall
                        : Theme.of(context).textTheme.titleMedium)
                    ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            planCard.subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textPrimary.withValues(alpha: 0.7),
              height: 1.4,
            ),
          ),
          SizedBox(height: compact ? 10 : 12),
          for (final task in planCard.tasks) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  task.done
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: palette.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    task.title,
                    style: compact
                        ? Theme.of(context).textTheme.bodySmall
                        : Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  task.timeLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textPrimary.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
            if (task != planCard.tasks.last) SizedBox(height: compact ? 8 : 10),
          ],
          SizedBox(height: compact ? 12 : 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: onAdjust,
                  child: const Text('调整'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: planCard.accepted ? null : onAccept,
                  child: Text(planCard.accepted ? '已加入' : '接受'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
