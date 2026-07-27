// 聊天输入栏组件：负责文本输入、模式切换和发送动作。
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../domain/chat_mode.dart';

class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.mode,
    required this.isBusy,
    required this.onSend,
    this.compact = false,
    this.keyboardVisible = false,
  });

  final ChatMode mode;
  final bool isBusy;
  final ValueChanged<String> onSend;
  final bool compact;
  final bool keyboardVisible;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isBusy) {
      return;
    }
    widget.onSend(text);
    _controller.clear();
    setState(() {});
  }

  void _applyStarter(String text) {
    _controller
      ..text = text
      ..selection = TextSelection.collapsed(offset: text.length);
    _focusNode.requestFocus();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final canSend = _controller.text.trim().isNotEmpty && !widget.isBusy;
    final palette = AppTheme.colorsOf(context);
    final showStarters =
        _controller.text.trim().isEmpty &&
        !widget.isBusy &&
        !widget.keyboardVisible;
    final modeIcon = switch (widget.mode) {
      ChatMode.normal => Icons.favorite_border_rounded,
      ChatMode.diary => Icons.menu_book_rounded,
      ChatMode.plan => Icons.event_note_rounded,
    };
    final modeLabel = switch (widget.mode) {
      ChatMode.normal => '聊聊',
      ChatMode.diary => '记录',
      ChatMode.plan => '计划',
    };
    final shellRadius = widget.keyboardVisible ? 22.0 : 28.0;

    return Container(
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 12 : 16,
        widget.keyboardVisible ? 4 : (widget.compact ? 6 : 10),
        widget.compact ? 12 : 16,
        widget.keyboardVisible ? 6 : (widget.compact ? 8 : 16),
      ),
      decoration: BoxDecoration(
        color: palette.background,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: EdgeInsets.fromLTRB(
              widget.compact ? 10 : 12,
              widget.compact ? 8 : 10,
              widget.compact ? 10 : 12,
              widget.compact ? 8 : 10,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(shellRadius),
              border: Border.all(
                color: canSend
                    ? palette.primary.withValues(alpha: 0.24)
                    : palette.textPrimary.withValues(alpha: 0.08),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: widget.keyboardVisible ? 10 : 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: widget.compact ? 34 : 38,
                  height: widget.compact ? 34 : 38,
                  decoration: BoxDecoration(
                    color: palette.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Icon(
                    modeIcon,
                    size: widget.compact ? 17 : 18,
                    color: palette.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: widget.compact ? 3 : 4,
                    textInputAction: TextInputAction.send,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _submit(),
                    enabled: !widget.isBusy,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      height: 1.35,
                      fontSize: widget.compact ? 15 : null,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      hintText: widget.keyboardVisible
                          ? widget.mode.hint
                          : '输入消息，$modeLabel一下',
                      hintStyle: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(
                            color: palette.textPrimary.withValues(alpha: 0.38),
                            fontSize: widget.compact ? 15 : null,
                          ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 0,
                        vertical: widget.compact ? 9 : 11,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: widget.compact ? 38 : 42,
                  height: widget.compact ? 38 : 42,
                  decoration: BoxDecoration(
                    color: canSend
                        ? palette.primary
                        : palette.background.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    onPressed: canSend ? _submit : null,
                    icon: widget.isBusy
                        ? SizedBox(
                            width: widget.compact ? 16 : 18,
                            height: widget.compact ? 16 : 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                canSend ? Colors.white : palette.textPrimary,
                              ),
                            ),
                          )
                        : Icon(
                            Icons.arrow_upward_rounded,
                            size: widget.compact ? 18 : 20,
                            color: canSend
                                ? Colors.white
                                : palette.textPrimary.withValues(alpha: 0.34),
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (showStarters) ...[
            SizedBox(height: widget.compact ? 8 : 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (
                    var i = 0;
                    i <
                        (widget.compact
                            ? widget.mode.starters.take(3).length
                            : widget.mode.starters.length);
                    i++
                  ) ...[
                    _StarterChip(
                      label: widget.compact
                          ? widget.mode.starters.take(3).elementAt(i)
                          : widget.mode.starters[i],
                      compact: widget.compact,
                      onTap: () => _applyStarter(widget.mode.starters[i]),
                    ),
                    if (i !=
                        (widget.compact
                                ? widget.mode.starters.take(3).length
                                : widget.mode.starters.length) -
                            1)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StarterChip extends StatelessWidget {
  const _StarterChip({
    required this.label,
    required this.compact,
    required this.onTap,
  });

  final String label;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 7 : 8,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: palette.textPrimary.withValues(alpha: 0.06),
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: compact ? 11.5 : null,
            color: palette.textPrimary.withValues(alpha: 0.82),
          ),
        ),
      ),
    );
  }
}
