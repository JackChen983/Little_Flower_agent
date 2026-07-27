import 'dart:async';
import 'dart:convert';

import '../../../core/constants/app_clock.dart';
import '../../../core/storage/app_prefs.dart';
import '../domain/chat_mode.dart';
import '../domain/chat_session.dart';
import '../domain/message.dart';
import 'chat_repository.dart';

/// 聊天模块的本地仓储实现，负责会话持久化和 mock 流式回复。
class MockChatRepository implements ChatRepository {
  static const _sessionsKey = 'chat.sessions';
  static const _currentSessionKey = 'chat.current_session';
  static const _messagesPrefix = 'chat.messages.';

  List<ChatSessionSummary>? _cachedSessions;
  final Map<String, List<Message>> _cachedMessages = {};
  String? _cachedCurrentSessionId;

  @override
  /// 恢复当前会话，没有历史时自动创建默认会话。
  Future<String> restoreCurrentSessionId() async {
    final sessions = _loadSessions();
    if (sessions.isEmpty) {
      final sessionId = _createDefaultSession();
      _cachedCurrentSessionId = sessionId;
      return sessionId;
    }

    final stored =
        _cachedCurrentSessionId ??
        AppPrefs.instance.getString(_currentSessionKey);
    if (stored != null && sessions.any((session) => session.id == stored)) {
      _cachedCurrentSessionId = stored;
      return stored;
    }

    final fallback = sessions.first.id;
    _cachedCurrentSessionId = fallback;
    unawaited(AppPrefs.instance.setString(_currentSessionKey, fallback));
    return fallback;
  }

  @override
  Future<List<ChatSessionSummary>> listSessions() async {
    return _loadSessions();
  }

  @override
  Future<List<Message>> restoreMessages(String sessionId) async {
    if (_cachedMessages.containsKey(sessionId)) {
      return _cachedMessages[sessionId]!;
    }

    final raw = AppPrefs.instance.getString('$_messagesPrefix$sessionId');
    if (raw != null && raw.isNotEmpty) {
      final decoded = (jsonDecode(raw) as List<dynamic>)
          .map(
            (item) => Message.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      _cachedMessages[sessionId] = decoded;
      return decoded;
    }

    final sessions = _loadSessions();
    if (!sessions.any((session) => session.id == sessionId)) {
      final createdId = _createDefaultSession();
      if (createdId == sessionId) {
        return _cachedMessages[createdId] ?? _defaultMessages();
      }
    }

    final defaults = _defaultMessages();
    _cachedMessages[sessionId] = defaults;
    unawaited(
      AppPrefs.instance.setString(
        '$_messagesPrefix$sessionId',
        jsonEncode(defaults.map((message) => message.toJson()).toList()),
      ),
    );
    return defaults;
  }

  @override
  /// 保存会话消息，并同步更新会话标题、预览和排序时间。
  Future<void> saveMessages({
    required String sessionId,
    required List<Message> messages,
    bool syncRemote = true,
  }) async {
    _cachedMessages[sessionId] = List<Message>.from(messages);
    await AppPrefs.instance.setString(
      '$_messagesPrefix$sessionId',
      jsonEncode(messages.map((message) => message.toJson()).toList()),
    );

    final sessions = _loadSessions();
    final preview = _buildPreview(messages);
    final updatedAt = messages.isEmpty ? AppClock.today : messages.last.time;
    final index = sessions.indexWhere((session) => session.id == sessionId);
    if (index >= 0) {
      final session = sessions[index];
      sessions[index] = session.copyWith(
        title: _resolveSessionTitle(session: session, messages: messages),
        updatedAt: updatedAt,
        preview: preview,
        messageCount: messages.length,
      );
      await _persistSessions(sessions);
    }
  }

  @override
  /// 新建一个会话，并自动切换到该会话。
  Future<String> createSession({String? title}) async {
    final sessions = _loadSessions();
    final now = AppClock.now.add(Duration(minutes: sessions.length + 1));
    final sessionId = 'session-${DateTime.now().microsecondsSinceEpoch}';
    final sessionTitle = title?.trim().isNotEmpty == true
        ? title!.trim()
        : '新的聊天 ${sessions.length + 1}';
    final messages = _defaultMessages();

    final nextSession = ChatSessionSummary(
      id: sessionId,
      title: sessionTitle,
      updatedAt: now,
      preview: messages.first.content,
      messageCount: messages.length,
    );
    final nextSessions = [nextSession, ...sessions];
    _cachedMessages[sessionId] = messages;
    _cachedCurrentSessionId = sessionId;

    await AppPrefs.instance.setString(
      '$_messagesPrefix$sessionId',
      jsonEncode(messages.map((message) => message.toJson()).toList()),
    );
    await _persistSessions(nextSessions);
    await AppPrefs.instance.setString(_currentSessionKey, sessionId);
    return sessionId;
  }

  @override
  Future<void> renameSession({
    required String sessionId,
    required String title,
  }) async {
    final sessions = _loadSessions();
    final index = sessions.indexWhere((session) => session.id == sessionId);
    if (index == -1) {
      return;
    }
    sessions[index] = sessions[index].copyWith(title: title.trim());
    await _persistSessions(sessions);
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    final sessions = _loadSessions();
    final nextSessions = sessions
        .where((session) => session.id != sessionId)
        .toList();
    _cachedMessages.remove(sessionId);
    await AppPrefs.instance.remove('$_messagesPrefix$sessionId');

    if (nextSessions.isEmpty) {
      final nextId = _createDefaultSession();
      _cachedCurrentSessionId = nextId;
      return;
    }

    await _persistSessions(nextSessions);
    if ((_cachedCurrentSessionId ??
            AppPrefs.instance.getString(_currentSessionKey)) ==
        sessionId) {
      _cachedCurrentSessionId = nextSessions.first.id;
      await AppPrefs.instance.setString(
        _currentSessionKey,
        nextSessions.first.id,
      );
    }
  }

  @override
  Future<void> clearSession(String sessionId) async {
    final defaults = _defaultMessages();
    _cachedMessages[sessionId] = defaults;
    await AppPrefs.instance.setString(
      '$_messagesPrefix$sessionId',
      jsonEncode(defaults.map((message) => message.toJson()).toList()),
    );

    final sessions = _loadSessions();
    final index = sessions.indexWhere((session) => session.id == sessionId);
    if (index == -1) {
      return;
    }

    sessions[index] = sessions[index].copyWith(
      title: '新的聊天',
      updatedAt: AppClock.atTime(hour: 8, minute: 30),
      preview: defaults.first.content,
      messageCount: defaults.length,
    );
    await _persistSessions(sessions);
  }

  @override
  Future<void> setCurrentSession(String sessionId) async {
    _cachedCurrentSessionId = sessionId;
    await AppPrefs.instance.setString(_currentSessionKey, sessionId);
  }

  @override
  /// 模拟后端流式回复，让前端先能看到逐字输出效果。
  Stream<String> streamReply({
    required String sessionId,
    required String input,
    required ChatMode mode,
    required List<Message> history,
    required ChatReplyContext context,
  }) async* {
    final reply = switch (mode) {
      ChatMode.normal => _mockChatReply(input, context: context),
      ChatMode.diary => _mockDiaryReply(context),
      ChatMode.plan => '我先陪你把它变成一个不吓人的小计划。',
    };

    for (final chunk in _chunkText(reply)) {
      await Future<void>.delayed(const Duration(milliseconds: 90));
      yield chunk;
    }
  }

  /// 从本地缓存恢复全部会话，并按更新时间倒序排列。
  List<ChatSessionSummary> _loadSessions() {
    if (_cachedSessions != null) {
      return [..._cachedSessions!];
    }

    final raw = AppPrefs.instance.getString(_sessionsKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded =
          (jsonDecode(raw) as List<dynamic>)
              .map(
                (item) => ChatSessionSummary.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
              )
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _cachedSessions = decoded;
      return [...decoded];
    }

    _createDefaultSession();
    return [...?_cachedSessions];
  }

  /// 生成默认欢迎语，保证首次进入聊天页就有可见内容。
  String _createDefaultSession() {
    final sessionId = 'session-default';
    final messages = _defaultMessages();
    final session = ChatSessionSummary(
      id: sessionId,
      title: '新的聊天',
      updatedAt: AppClock.atTime(hour: 8, minute: 30),
      preview: messages.first.content,
      messageCount: messages.length,
    );
    _cachedSessions = [session];
    _cachedMessages[sessionId] = messages;
    _cachedCurrentSessionId = sessionId;
    unawaited(_persistSessions([session]));
    unawaited(
      AppPrefs.instance.setString(
        '$_messagesPrefix$sessionId',
        jsonEncode(messages.map((message) => message.toJson()).toList()),
      ),
    );
    unawaited(AppPrefs.instance.setString(_currentSessionKey, sessionId));
    return sessionId;
  }

  Future<void> _persistSessions(List<ChatSessionSummary> sessions) async {
    sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _cachedSessions = sessions;
    await AppPrefs.instance.setString(
      _sessionsKey,
      jsonEncode(sessions.map((session) => session.toJson()).toList()),
    );
  }

  List<Message> _defaultMessages() {
    return [
      Message(
        id: 'msg_1',
        role: MessageRole.assistant,
        content: '早安，我在。今天想先随便聊聊，还是让我帮你记点什么？',
        time: AppClock.atTime(hour: 8, minute: 30),
        type: MessageType.chat,
        status: MessageStatus.done,
      ),
    ];
  }

  String _buildPreview(List<Message> messages) {
    for (final message in messages.reversed) {
      if (message.content.trim().isNotEmpty) {
        return message.content.trim();
      }
    }
    return '还没有内容';
  }

  String _resolveSessionTitle({
    required ChatSessionSummary session,
    required List<Message> messages,
  }) {
    if (!_isDefaultTitle(session.title)) {
      return session.title;
    }

    for (final message in messages) {
      if (!message.isUser) {
        continue;
      }
      final content = message.content.trim();
      if (content.isEmpty) {
        continue;
      }
      return _truncateTitle(content);
    }
    return session.title;
  }

  bool _isDefaultTitle(String title) {
    return title == '新的聊天' || title.startsWith('新的聊天 ');
  }

  String _truncateTitle(String text) {
    const maxLength = 12;
    if (text.length <= maxLength) {
      return text;
    }
    return '${text.substring(0, maxLength)}...';
  }

  List<String> _chunkText(String text) {
    const size = 5;
    final chunks = <String>[];
    for (var i = 0; i < text.length; i += size) {
      final end = (i + size < text.length) ? i + size : text.length;
      chunks.add(text.substring(i, end));
    }
    return chunks;
  }

  /// 生成带人设和记忆感知的本地回复，用来模拟后端陪伴风格。
  String _mockChatReply(String text, {required ChatReplyContext context}) {
    final normalized = text.replaceAll('？', '').replaceAll('?', '');
    final memoryCue = _memoryCue(text, context.memorySummaries);
    final styleLead = _styleLead(context);
    final address = context.userDisplayName == '你'
        ? '你'
        : context.userDisplayName;

    if (normalized.contains('累') || normalized.contains('烦')) {
      final gentle = context.sensitivityLevel >= 0.65
          ? '我们先不急着解决全部，只拿出最刺手的一小块。'
          : '先确认眼下最卡你的那一小块，会更容易动起来。';
      return '$styleLead听起来这件事已经压在$address心上一会儿了。$memoryCue$gentle';
    }

    if (normalized.contains('开心') || normalized.contains('顺利')) {
      final energetic = context.energyLevel >= 0.5
          ? '这种顺利值得多停一秒，好好收下。'
          : '先把这份顺利轻轻收好，也算给今天留个亮点。';
      return '$styleLead$energetic$memoryCue你可以再多说一点细节，我想替你把今天的亮点记住。';
    }

    final closing = context.energyLevel >= 0.55
        ? '要是你愿意，我们继续往下聊，我也可以顺手帮你记成日记或拆成计划。'
        : '如果你愿意，我们就顺着这一点慢慢聊，也可以把它记成日记或拆成计划。';
    return '$styleLead我听见啦。你刚刚提到“$text”。$memoryCue$closing';
  }

  String _mockDiaryReply(ChatReplyContext context) {
    final styleLead = _styleLead(context);
    final memoryCue = context.memorySummaries.any((item) => item.contains('细腻'))
        ? '我会尽量把那些细小感受也留住。'
        : '';
    return '$styleLead你继续说，我会顺着这些线索陪你理一理。$memoryCue等你觉得差不多了，我再帮你整理成一篇更完整的日记。';
  }

  String _styleLead(ChatReplyContext context) {
    final prefix = context.companionName.isEmpty
        ? ''
        : '${context.companionName}在。';
    if (context.sensitivityLevel >= 0.7) {
      return '$prefix ';
    }
    if (context.energyLevel >= 0.65) {
      return '$prefix 我跟着你一起往前。';
    }
    return '$prefix ';
  }

  String _memoryCue(String text, List<String> memorySummaries) {
    final matched = _matchMemories(text, memorySummaries);
    if (matched.isEmpty) {
      return '';
    }
    final cue = matched.first;
    if (cue.contains('温柔提醒')) {
      return '我记得你更吃温柔一点的节奏，所以我先不催你。';
    }
    if (cue.contains('周五') || cue.contains('疲惫')) {
      return '我记得你这种时候通常已经有点透支了，所以先陪你缓一下。';
    }
    if (cue.contains('家人')) {
      return '我知道家里的事对你不是小事，所以这份在意我会认真接住。';
    }
    if (cue.contains('安静')) {
      return '我记得你压力上来的时候更需要安静一点的陪伴。';
    }
    if (cue.contains('鼓励')) {
      return '我知道你现在更需要一点被接住的感觉。';
    }
    return '我记得这对你来说不是随口一提。';
  }

  List<String> _matchMemories(String text, List<String> memorySummaries) {
    final matches = <String>[];
    for (final memory in memorySummaries) {
      if ((memory.contains('温柔提醒') || memory.contains('催')) &&
          (text.contains('提醒') || text.contains('催') || text.contains('任务'))) {
        matches.add(memory);
      }
      if ((memory.contains('周五') || memory.contains('疲惫')) &&
          (text.contains('累') || text.contains('烦') || text.contains('疲惫'))) {
        matches.add(memory);
      }
      if (memory.contains('家人') &&
          (text.contains('家') || text.contains('妈妈') || text.contains('电话'))) {
        matches.add(memory);
      }
      if (memory.contains('安静') &&
          (text.contains('安静') ||
              text.contains('想静静') ||
              text.contains('别打扰'))) {
        matches.add(memory);
      }
      if (memory.contains('鼓励') &&
          (text.contains('没动力') ||
              text.contains('夸') ||
              text.contains('撑不住'))) {
        matches.add(memory);
      }
    }
    return matches;
  }
}
