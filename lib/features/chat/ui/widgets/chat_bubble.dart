/// 单条聊天气泡组件，负责区分用户消息、陪伴回复和计划卡消息。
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
    final isUser = message.isUser;
    final alignment = isUser ? Alignment.centerRight : Alignment.centerLeft;
    final bubbleColor = isUser ? palette.userBubble : palette.assistantBubble;
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(isUser ? 20 : 8),
      bottomRight: Radius.circular(isUser ? 8 : 20),
    );

    return Align(
      alignment: alignment,
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: borderRadius,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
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
                              color: palette.textPrimary.withOpacity(0.52),
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (message.content.isNotEmpty)
                      Text(
                        message.content,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              height: 1.58,
                            ),
                      ),
                    if (message.planCard case final planCard?) ...[
                      if (message.content.isNotEmpty) const SizedBox(height: 12),
                      _PlanCard(
                        planCard: planCard,
                        onAccept: onAcceptPlan,
                        onAdjust: onAdjustPlan,
                      ),
                    ],
                    if (message.status == MessageStatus.streaming &&
                        message.content.isEmpty) ...[
                      _StreamingHint(
                        label: '正在整理回复',
                        color: palette.textPrimary.withOpacity(0.66),
                      ),
                    ],
                    if (message.status == MessageStatus.failed) ...[
                      const SizedBox(height: 10),
                      Text(
                        '这条回复中途停住了，可以再发一次。',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: palette.textPrimary.withOpacity(0.56),
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              timeLabel,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textPrimary.withOpacity(0.5),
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
  const _StreamingHint({
    required this.label,
    required this.color,
  });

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
              color: color.withOpacity(0.42 + index * 0.16),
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
    this.onAccept,
    this.onAdjust,
  });

  final PlanCardData planCard;
  final VoidCallback? onAccept;
  final VoidCallback? onAdjust;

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
          Text(
            planCard.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            planCard.subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary.withOpacity(0.7),
                  height: 1.4,
                ),
          ),
          const SizedBox(height: 12),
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
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  task.timeLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textPrimary.withOpacity(0.6),
                      ),
                ),
              ],
            ),
            if (task != planCard.tasks.last) const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),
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
