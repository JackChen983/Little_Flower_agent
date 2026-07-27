import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_clock.dart';
import '../../../core/memory/memory_extraction_provider.dart';
import '../../../core/memory/memory_extraction_service.dart';
import '../../diary/application/diary_controller.dart';
import '../../diary/domain/diary_entry.dart';
import '../../plan/application/plan_controller.dart';
import '../../plan/data/plan_repository.dart';
import '../../plan/domain/plan_item.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/data/settings_repository.dart';
import '../../settings/domain/settings_overview.dart';
import '../data/api_chat_repository.dart';
import '../data/chat_repository.dart';
import '../domain/chat_mode.dart';
import '../domain/chat_session.dart';
import '../domain/message.dart';

/// 聊天仓储提供者，后续接入接口时替换成真实实现即可。
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ApiChatRepository(
    settingsRepository: ref.read(settingsRepositoryProvider),
  );
});

/// 聊天页主控制器，统一管理会话、消息流、计划卡和记忆提炼。
final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);

/// 聊天页状态：当前会话、消息列表、模式和回复中的状态都集中在这里。
class ChatState {
  const ChatState({
    required this.currentSessionId,
    required this.sessions,
    required this.messages,
    required this.mode,
    required this.isResponding,
  });

  final String currentSessionId;
  final List<ChatSessionSummary> sessions;
  final List<Message> messages;
  final ChatMode mode;
  final bool isResponding;

  ChatState copyWith({
    String? currentSessionId,
    List<ChatSessionSummary>? sessions,
    List<Message>? messages,
    ChatMode? mode,
    bool? isResponding,
  }) {
    return ChatState(
      currentSessionId: currentSessionId ?? this.currentSessionId,
      sessions: sessions ?? this.sessions,
      messages: messages ?? this.messages,
      mode: mode ?? this.mode,
      isResponding: isResponding ?? this.isResponding,
    );
  }
}

class ChatController extends Notifier<ChatState> {
  late final ChatRepository _chatRepository;
  late final PlanRepository _planRepository;
  late final SettingsRepository _settingsRepository;
  late final MemoryExtractionService _memoryExtractionService;
  late int _idSeed;

  @override
  /// 初始化聊天模块，并恢复上一次打开的会话内容。
  ChatState build() {
    _chatRepository = ref.read(chatRepositoryProvider);
    _planRepository = ref.read(planRepositoryProvider);
    _settingsRepository = ref.read(settingsRepositoryProvider);
    _memoryExtractionService = ref.read(memoryExtractionServiceProvider);
    _idSeed = 0;
    unawaited(_initialize());

    return ChatState(
      currentSessionId: 'session-default',
      sessions: const [],
      messages: const [],
      mode: ChatMode.normal,
      isResponding: false,
    );
  }

  /// 切换当前输入模式：普通聊天、日记记录或计划拆解。
  void selectMode(ChatMode mode) {
    state = state.copyWith(mode: mode);
  }

  /// 把某条消息手动保存成长期记忆。
  Future<MemorySaveResult> saveMessageAsMemory({
    required Message message,
    required String summary,
  }) async {
    final result = await _settingsRepository.saveMemoryDraft(
      CompanionMemoryDraft(
        summary: summary.trim(),
        source: message.isUser ? '聊天摘录' : '陪伴反馈',
      ),
    );
    if (result.created) {
      ref.invalidate(settingsControllerProvider);
    }
    return result;
  }

  /// 把聊天里的片段塞到指定日期的日记素材里。
  Future<void> addMessageToDiary(Message message) async {
    final text = message.content.trim();
    if (text.isEmpty) {
      return;
    }
    await ref.read(diaryControllerProvider.notifier).addMaterialFromChat(text);
  }

  /// 从一句自然语言里生成计划卡，并插入聊天流里展示。
  Future<void> generatePlanFromMessage(Message message) async {
    final text = message.content.trim();
    if (text.isEmpty) {
      return;
    }
    _appendAssistantMessage(
      content: '我先把这句话拆成一个轻一点的计划，你看看要不要收下。',
      type: MessageType.feedback,
    );
    _appendMessage(
      Message(
        id: _nextId(),
        role: MessageRole.assistant,
        content: '',
        time: _nextMessageTime(),
        type: MessageType.planCard,
        status: MessageStatus.done,
        planCard: await _planRepository.parseNaturalLanguage(text),
      ),
    );
    await _persistMessages();
  }

  Future<void> markPlanAccepted(String messageId) async {
    final updated = [
      for (final message in state.messages)
        if (message.id == messageId && message.planCard != null)
          message.copyWith(planCard: message.planCard!.copyWith(accepted: true))
        else
          message,
    ];
    state = state.copyWith(messages: updated);
    await _persistMessages();
  }

  /// 调整聊天里的计划卡内容，先更新会话内预览，正式接受时再落到计划模块。
  Future<void> updatePlanCard({
    required String messageId,
    required PlanCardData planCard,
  }) async {
    final updated = [
      for (final message in state.messages)
        if (message.id == messageId && message.planCard != null)
          message.copyWith(planCard: planCard)
        else
          message,
    ];
    state = state.copyWith(messages: updated);
    await _persistMessages();
  }

  Future<void> addPlanCompletionFeedback(PlanItem item) async {
    final feedback = _planCompletionFeedback(item.title);
    _appendAssistantMessage(content: feedback, type: MessageType.feedback);
    await _persistMessages();
  }

  Future<void> shareDiaryReflection(DiaryEntry entry) async {
    final preview = entry.polishedContent.trim().isEmpty
        ? entry.rawSegments.take(3).join('，')
        : entry.polishedContent;

    _appendMessage(
      Message(
        id: _nextId(),
        role: MessageRole.user,
        content: '想跟你聊聊这篇日记：$preview',
        time: _nextMessageTime(),
        type: MessageType.diary,
        status: MessageStatus.done,
      ),
    );

    _appendAssistantMessage(
      content: _diaryShareReply(entry),
      type: MessageType.feedback,
    );
    final createdCount = await _captureMemories(
      _memoryExtractionService.extractFromDiary(entry),
    );
    if (createdCount > 0) {
      _appendAssistantMessage(
        content: '我顺手记下了这篇日记里比较重要的感受，以后会更懂你一点。',
        type: MessageType.feedback,
      );
    }
    await _persistMessages();
  }

  Future<void> createSession() async {
    final sessionId = await _chatRepository.createSession();
    await _loadSession(sessionId);
  }

  Future<void> switchSession(String sessionId) async {
    if (sessionId == state.currentSessionId) {
      return;
    }
    await _chatRepository.setCurrentSession(sessionId);
    await _loadSession(sessionId);
  }

  Future<void> renameSession({
    required String sessionId,
    required String title,
  }) async {
    if (title.trim().isEmpty) {
      return;
    }
    await _chatRepository.renameSession(
      sessionId: sessionId,
      title: title.trim(),
    );
    await _refreshSessions();
  }

  Future<void> deleteSession(String sessionId) async {
    final deletingCurrent = sessionId == state.currentSessionId;
    await _chatRepository.deleteSession(sessionId);
    if (deletingCurrent) {
      final nextSessionId = await _chatRepository.restoreCurrentSessionId();
      await _loadSession(nextSessionId);
      return;
    }
    await _refreshSessions();
  }

  Future<void> clearCurrentSession() async {
    await _chatRepository.clearSession(state.currentSessionId);
    await _loadSession(state.currentSessionId);
  }

  /// 发送消息并驱动流式回复，同时根据模式联动日记或计划模块。
  Future<void> sendMessage(String input) async {
    final text = input.trim();
    if (text.isEmpty || state.isResponding) {
      return;
    }

    final selectedMode = state.mode;

    _appendMessage(
      Message(
        id: _nextId(),
        role: MessageRole.user,
        content: text,
        time: _nextMessageTime(),
        type: _mapModeToType(selectedMode),
        status: MessageStatus.done,
      ),
    );

    state = state.copyWith(isResponding: true);
    await _persistMessages(syncRemote: false);

    try {
      switch (selectedMode) {
        case ChatMode.normal:
          await _streamAssistantReply(
            text,
            mode: selectedMode,
            context: await _buildReplyContext(),
            syncRemoteAtEnd: false,
          );
          await _maybeCaptureChatMemory(text);
          break;
        case ChatMode.diary:
          await ref
              .read(diaryControllerProvider.notifier)
              .addMaterialFromChat(text);
          await _streamAssistantReply(
            text,
            mode: selectedMode,
            type: MessageType.diary,
            context: await _buildReplyContext(),
            syncRemoteAtEnd: false,
          );
          await _maybeCaptureChatMemory(text);
          break;
        case ChatMode.plan:
          await _streamAssistantReply(
            text,
            mode: selectedMode,
            context: await _buildReplyContext(),
            syncRemoteAtEnd: false,
          );
          _appendMessage(
            Message(
              id: _nextId(),
              role: MessageRole.assistant,
              content: '',
              time: _nextMessageTime(),
              type: MessageType.planCard,
              status: MessageStatus.done,
              planCard: await _planRepository.parseNaturalLanguage(text),
            ),
          );
          await _persistMessages();
          break;
      }
    } on ChatRepositoryException catch (error) {
      _appendAssistantMessage(
        content: error.message,
        type: MessageType.feedback,
      );
      await _persistMessages();
    } catch (error) {
      _appendAssistantMessage(
        content: '聊天服务暂时出了点问题：$error',
        type: MessageType.feedback,
      );
      await _persistMessages();
    } finally {
      state = state.copyWith(isResponding: false);
    }
  }

  /// 模拟流式消息更新过程，让 UI 逐段显示 AI 回复。
  Future<void> _streamAssistantReply(
    String input, {
    required ChatMode mode,
    MessageType type = MessageType.chat,
    required ChatReplyContext context,
    bool syncRemoteAtEnd = true,
  }) async {
    final message = Message(
      id: _nextId(),
      role: MessageRole.assistant,
      content: '',
      time: _nextMessageTime(),
      type: type,
      status: MessageStatus.streaming,
    );

    _appendMessage(message);

    var current = '';
    try {
      await for (final chunk in _chatRepository.streamReply(
        sessionId: state.currentSessionId,
        input: input,
        mode: mode,
        history: state.messages,
        context: context,
      )) {
        current += chunk;
        _replaceMessage(
          message.id,
          message.copyWith(content: current, status: MessageStatus.streaming),
        );
      }
    } catch (_) {
      if (current.isEmpty) {
        state = state.copyWith(
          messages: [
            for (final item in state.messages)
              if (item.id != message.id) item,
          ],
        );
      } else {
        _replaceMessage(
          message.id,
          message.copyWith(content: current, status: MessageStatus.failed),
        );
      }
      rethrow;
    }

    _replaceMessage(
      message.id,
      message.copyWith(content: current, status: MessageStatus.done),
    );
    await _persistMessages(syncRemote: syncRemoteAtEnd);
  }

  void _appendMessage(Message message) {
    state = state.copyWith(messages: [...state.messages, message]);
  }

  void _appendAssistantMessage({
    required String content,
    required MessageType type,
  }) {
    _appendMessage(
      Message(
        id: _nextId(),
        role: MessageRole.assistant,
        content: content,
        time: _nextMessageTime(),
        type: type,
        status: MessageStatus.done,
      ),
    );
  }

  void _replaceMessage(String id, Message next) {
    final updated = [
      for (final message in state.messages)
        if (message.id == id) next else message,
    ];
    state = state.copyWith(messages: updated);
  }

  MessageType _mapModeToType(ChatMode mode) {
    return switch (mode) {
      ChatMode.normal => MessageType.chat,
      ChatMode.diary => MessageType.diary,
      ChatMode.plan => MessageType.planCard,
    };
  }

  String _nextId() {
    _idSeed += 1;
    return 'msg_$_idSeed';
  }

  DateTime _nextMessageTime() {
    return AppClock.now.add(Duration(seconds: _idSeed));
  }

  String _planCompletionFeedback(String title) {
    if (title.contains('周报')) {
      return '周报这件事你已经稳稳收掉了，辛苦那口气可以先放下来。';
    }
    if (title.contains('电话')) {
      return '这通电话打出去很不容易，但你没有把在意的人放到明天。';
    }
    return '$title 完成啦。你不是靠催着自己往前走，是一步一步把它做完了。';
  }

  String _diaryShareReply(DiaryEntry entry) {
    final mood = entry.moodTag;
    return '我看完了。整篇日记里最明显的是“$mood”的底色，而且你把那些细小的感受都留住了。'
        '如果你愿意，我们可以继续聊聊今天最想被接住的那一段。';
  }

  Future<void> _maybeCaptureChatMemory(String input) async {
    final createdCount = await _captureMemories(
      _memoryExtractionService.extractFromChat(input),
    );
    if (createdCount <= 0) {
      return;
    }
    _appendAssistantMessage(
      content: createdCount == 1
          ? '我先记住了你刚刚提到的这一点，后面会按这个节奏陪你。'
          : '我先记住了你刚刚提到的几件事，后面会按这个节奏陪你。',
      type: MessageType.feedback,
    );
    await _persistMessages();
  }

  Future<void> _loadSession(
    String sessionId, {
    bool refreshSessions = true,
  }) async {
    final messages = await _chatRepository.restoreMessages(sessionId);
    _idSeed = messages.length;
    state = state.copyWith(
      currentSessionId: sessionId,
      sessions: refreshSessions
          ? await _chatRepository.listSessions()
          : state.sessions,
      messages: messages,
      mode: ChatMode.normal,
      isResponding: false,
    );
  }

  /// 统一保存当前会话消息，并回刷会话概览列表。
  Future<void> _persistMessages({bool syncRemote = true}) async {
    await _chatRepository.saveMessages(
      sessionId: state.currentSessionId,
      messages: state.messages,
      syncRemote: syncRemote,
    );
    await _refreshSessions();
  }

  Future<void> _initialize() async {
    try {
      final sessionId = await _chatRepository.restoreCurrentSessionId();
      final sessions = await _chatRepository.listSessions();
      final messages = await _chatRepository.restoreMessages(sessionId);
      _idSeed = messages.length;
      state = state.copyWith(
        currentSessionId: sessionId,
        sessions: sessions,
        messages: messages,
        mode: ChatMode.normal,
        isResponding: false,
      );
    } catch (_) {
      // 初始化加载失败时先保留空状态，避免页面直接崩掉。
    }
  }

  Future<void> _refreshSessions() async {
    state = state.copyWith(sessions: await _chatRepository.listSessions());
  }

  Future<int> _captureMemories(List<CompanionMemoryDraft> drafts) async {
    var createdCount = 0;
    for (final draft in drafts) {
      final result = await _settingsRepository.saveMemoryDraft(draft);
      if (result.created) {
        createdCount += 1;
      }
    }
    if (createdCount > 0) {
      ref.invalidate(settingsControllerProvider);
    }
    return createdCount;
  }

  /// 读取用户画像和长期记忆，组织成聊天上下文供仓储使用。
  Future<ChatReplyContext> _buildReplyContext() async {
    final profile = await _settingsRepository.loadProfile();
    final memories = _settingsRepository.loadMemories()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        return a.id.compareTo(b.id);
      });
    return ChatReplyContext(
      companionName: profile.companionName,
      userDisplayName: profile.userDisplayName,
      energyLevel: profile.energyLevel,
      sensitivityLevel: profile.sensitivityLevel,
      memorySummaries: memories
          .where((item) => item.useInReply)
          .map((item) => item.summary)
          .toList(),
    );
  }
}
