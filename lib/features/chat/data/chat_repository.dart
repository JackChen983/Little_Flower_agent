import '../domain/chat_mode.dart';
import '../domain/chat_session.dart';
import '../domain/message.dart';

/// 聊天回复上下文：把陪伴设定和长期记忆一起交给仓储实现。
class ChatReplyContext {
  const ChatReplyContext({
    required this.companionName,
    required this.userDisplayName,
    required this.energyLevel,
    required this.sensitivityLevel,
    required this.memorySummaries,
  });

  final String companionName;
  final String userDisplayName;
  final double energyLevel;
  final double sensitivityLevel;
  final List<String> memorySummaries;
}

/// 聊天接口异常：用于把网络或服务端问题以可读文案抛给上层页面。
class ChatRepositoryException implements Exception {
  const ChatRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 聊天模块仓储接口，后续接后端时主要替换这一层。
abstract class ChatRepository {
  Future<String> restoreCurrentSessionId();

  Future<List<ChatSessionSummary>> listSessions();

  Future<List<Message>> restoreMessages(String sessionId);

  Future<void> saveMessages({
    required String sessionId,
    required List<Message> messages,
    bool syncRemote = true,
  });

  Future<String> createSession({String? title});

  Future<void> renameSession({
    required String sessionId,
    required String title,
  });

  Future<void> deleteSession(String sessionId);

  Future<void> clearSession(String sessionId);

  Future<void> setCurrentSession(String sessionId);

  /// 对齐 `POST /api/chat/stream`，按流式片段返回回复内容。
  Stream<String> streamReply({
    required String sessionId,
    required String input,
    required ChatMode mode,
    required List<Message> history,
    required ChatReplyContext context,
  });
}
