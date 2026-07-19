/// 聊天输入模式：决定当前消息更偏普通聊天、日记记录还是计划拆解。
enum ChatMode {
  normal(
    label: '闲聊中',
    hint: '输入消息，聊聊今天',
    tone: '轻松接住',
    starters: ['今天有点乱', '想先随便说说', '我有点累了'],
  ),
  diary(
    label: '记录今天',
    hint: '说说今天发生了什么，我帮你收集素材',
    tone: '顺手留痕',
    starters: ['今天先记三件事', '刚刚有个瞬间想记下', '这会儿心情有点复杂'],
  ),
  plan(
    label: '计划模式',
    hint: '把你想做的事告诉我，我帮你拆成计划',
    tone: '拆轻一点',
    starters: ['今晚要做的事有点多', '帮我排一下先后', '这件事我总想拖'],
  );

  const ChatMode({
    required this.label,
    required this.hint,
    required this.tone,
    required this.starters,
  });

  final String label;
  final String hint;
  final String tone;
  final List<String> starters;
}
