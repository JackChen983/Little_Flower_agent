import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/constants/api_paths.dart';
import '../../../core/storage/app_prefs.dart';
import '../domain/chat_mode.dart';
import '../domain/chat_session.dart';
import '../domain/message.dart';
import '../../settings/data/settings_repository.dart';
import 'chat_repository.dart';
import 'mock_chat_repository.dart';

/// 聊天接口仓储：优先走后端会话与流式聊天接口，本地缓存只负责兜住前端展示所需数据。
class ApiChatRepository extends MockChatRepository {
  ApiChatRepository({
    required SettingsRepository settingsRepository,
    http.Client? client,
  })  : _settingsRepository = settingsRepository,
        _client = client ?? http.Client();

  static const _sessionsKey = 'chat.sessions';
  static const _currentSessionKey = 'chat.current_session';
  static const _messagesPrefix = 'chat.messages.';

  final SettingsRepository _settingsRepository;
  final http.Client _client;

  @override
  Future<String> restoreCurrentSessionId() async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      return super.restoreCurrentSessionId();
    }

    try {
      final sessions = await _fetchSessions(baseUrl);
      if (sessions.isEmpty) {
        final created = await _createSessionRemote(baseUrl);
        await _persistCurrentSessionId(created.id);
        await _persistSessions([created]);
        return created.id;
      }

      final stored = AppPrefs.instance.getString(_currentSessionKey);
      final resolved = sessions.any((session) => session.id == stored)
          ? stored!
          : sessions.first.id;
      await _persistCurrentSessionId(resolved);
      await _persistSessions(sessions);
      return resolved;
    } on ChatRepositoryException {
      return super.restoreCurrentSessionId();
    }
  }

  @override
  Future<List<ChatSessionSummary>> listSessions() async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      return super.listSessions();
    }

    try {
      final sessions = await _fetchSessions(baseUrl);
      await _persistSessions(sessions);
      return sessions;
    } on ChatRepositoryException {
      return super.listSessions();
    }
  }

  @override
  Future<List<Message>> restoreMessages(String sessionId) async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      return super.restoreMessages(sessionId);
    }

    try {
      final messages = await _fetchMessages(baseUrl, sessionId);
      await _persistMessages(sessionId, messages);
      return messages;
    } on ChatRepositoryException {
      final cached = _readLocalMessages(sessionId);
      if (cached != null) {
        return cached;
      }
      return super.restoreMessages(sessionId);
    }
  }

  @override
  Future<void> saveMessages({
    required String sessionId,
    required List<Message> messages,
  }) async {
    await _persistMessages(sessionId, messages);

    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      await super.saveMessages(sessionId: sessionId, messages: messages);
      return;
    }

    final title = _resolveSessionTitle(
      sessionId: sessionId,
      messages: messages,
    );
    try {
      await _syncMessagesRemote(baseUrl, sessionId, messages);
      await _patchSession(baseUrl, sessionId, {'title': title});
      final sessions = await _fetchSessions(baseUrl);
      await _persistSessions(sessions);
    } on ChatRepositoryException {
      await super.saveMessages(sessionId: sessionId, messages: messages);
    }
  }

  @override
  Future<String> createSession({String? title}) async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      return super.createSession(title: title);
    }

    final created = await _createSessionRemote(baseUrl, title: title);
    await _persistCurrentSessionId(created.id);
    await _persistMessages(created.id, const []);
    final sessions = await _fetchSessions(baseUrl);
    await _persistSessions(sessions);
    return created.id;
  }

  @override
  Future<void> renameSession({
    required String sessionId,
    required String title,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      await super.renameSession(sessionId: sessionId, title: title);
      return;
    }

    await _patchSession(baseUrl, sessionId, {'title': title.trim()});
    final sessions = await _fetchSessions(baseUrl);
    await _persistSessions(sessions);
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      await super.deleteSession(sessionId);
      return;
    }

    await _deleteSessionRemote(baseUrl, sessionId);
    await AppPrefs.instance.remove('$_messagesPrefix$sessionId');

    final sessions = await _fetchSessions(baseUrl);
    if (sessions.isEmpty) {
      final created = await _createSessionRemote(baseUrl);
      await _persistSessions([created]);
      await _persistCurrentSessionId(created.id);
      await _persistMessages(created.id, const []);
      return;
    }

    final currentId = AppPrefs.instance.getString(_currentSessionKey);
    if (currentId == sessionId) {
      await _persistCurrentSessionId(sessions.first.id);
    }
    await _persistSessions(sessions);
  }

  @override
  Future<void> clearSession(String sessionId) async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      await super.clearSession(sessionId);
      return;
    }

    await _postWithoutBody(_buildUri(baseUrl, _sessionClearPath(sessionId)));
    await _persistMessages(sessionId, const []);
    final sessions = await _fetchSessions(baseUrl);
    await _persistSessions(sessions);
  }

  @override
  Future<void> setCurrentSession(String sessionId) async {
    await _persistCurrentSessionId(sessionId);
  }

  @override
  Stream<String> streamReply({
    required String sessionId,
    required String input,
    required ChatMode mode,
    required List<Message> history,
    required ChatReplyContext context,
  }) async* {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null) {
      throw const ChatRepositoryException('还没有配置后端地址，请先在“我的”页面填写接口地址。');
    }

    final request = http.Request(
      'POST',
      Uri.parse('$baseUrl${ApiPaths.chatStream}'),
    )
      ..headers.addAll(_jsonHeaders(accept: 'text/event-stream'))
      ..body = jsonEncode({
        'session_id': sessionId,
        'content': input,
        'history_hint': _buildHistoryHint(history),
        'mode_hint': mode.name,
      });

    try {
      final response = await _client.send(request).timeout(const Duration(seconds: 45));
      if (response.statusCode == 401) {
        throw const ChatRepositoryException('后端鉴权失败，请检查 Bearer Token 配置。');
      }
      if (response.statusCode >= 500) {
        throw ChatRepositoryException('后端服务暂时异常（${response.statusCode}），请稍后再试。');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = await response.stream.bytesToString();
        throw ChatRepositoryException(
          '聊天接口请求失败（${response.statusCode}）：${_compactError(detail)}',
        );
      }

      var emitted = false;
      await for (final event in _parseSseEvents(response.stream)) {
        final error = event['error'];
        if (error is String && error.trim().isNotEmpty) {
          throw ChatRepositoryException(error.trim());
        }
        final delta = event['delta'];
        if (delta is String && delta.isNotEmpty) {
          emitted = true;
          yield delta;
        }
        if (event['done'] == true) {
          break;
        }
      }

      if (!emitted) {
        throw const ChatRepositoryException('后端已连接，但没有返回可展示的回复内容。');
      }
    } on ChatRepositoryException {
      rethrow;
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('聊天接口响应超时了，可以稍后重试一次。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天接口连接失败：${error.message}');
    } catch (error) {
      throw ChatRepositoryException('聊天接口调用失败：$error');
    }
  }

  Future<String?> _resolveBaseUrl() async {
    final profile = await _settingsRepository.loadProfile();
    return _normalizeBaseUrl(profile.apiBaseUrl);
  }

  String? _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Uri _buildUri(String baseUrl, String path) {
    return Uri.parse('$baseUrl$path');
  }

  Map<String, String> _jsonHeaders({String accept = 'application/json'}) {
    return {
      'Content-Type': 'application/json',
      'Accept': accept,
      'Authorization': 'Bearer ${ApiPaths.defaultBearerToken}',
    };
  }

  Future<List<ChatSessionSummary>> _fetchSessions(String baseUrl) async {
    final uri = _buildUri(baseUrl, ApiPaths.chatSessions);
    try {
      final response = await _client
          .get(uri, headers: _jsonHeaders())
          .timeout(const Duration(seconds: 20));
      final decoded = _decodeJson(response);
      if (decoded is! List) {
        throw const ChatRepositoryException('聊天会话列表返回格式不正确。');
      }
      return decoded
          .whereType<Map>()
          .map((item) => _mapSession(Map<String, dynamic>.from(item)))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('聊天会话读取超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天会话接口连接失败：${error.message}');
    }
  }

  Future<List<Message>> _fetchMessages(String baseUrl, String sessionId) async {
    final uri = _buildUri(baseUrl, _sessionMessagesPath(sessionId));
    try {
      final response = await _client
          .get(uri, headers: _jsonHeaders())
          .timeout(const Duration(seconds: 20));
      final decoded = _decodeJson(response);
      if (decoded is! List) {
        throw const ChatRepositoryException('聊天消息列表返回格式不正确。');
      }
      return decoded
          .whereType<Map>()
          .map((item) => _mapMessage(Map<String, dynamic>.from(item)))
          .toList();
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('聊天消息读取超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天消息接口连接失败：${error.message}');
    }
  }

  Future<ChatSessionSummary> _createSessionRemote(
    String baseUrl, {
    String? title,
  }) async {
    final uri = _buildUri(baseUrl, ApiPaths.chatSessions);
    final body = <String, dynamic>{};
    final normalizedTitle = title?.trim();
    if (normalizedTitle != null && normalizedTitle.isNotEmpty) {
      body['title'] = normalizedTitle;
    }

    try {
      final response = await _client
          .post(uri, headers: _jsonHeaders(), body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));
      return _mapSession(_decodeJsonMap(response));
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('新建聊天会话超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天会话接口连接失败：${error.message}');
    }
  }

  Future<void> _patchSession(
    String baseUrl,
    String sessionId,
    Map<String, dynamic> payload,
  ) async {
    final uri = _buildUri(baseUrl, _sessionItemPath(sessionId));
    try {
      final response = await _client
          .patch(uri, headers: _jsonHeaders(), body: jsonEncode(payload))
          .timeout(const Duration(seconds: 20));
      _decodeJson(response);
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('更新聊天会话超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天会话接口连接失败：${error.message}');
    }
  }

  Future<void> _syncMessagesRemote(
    String baseUrl,
    String sessionId,
    List<Message> messages,
  ) async {
    final uri = _buildUri(baseUrl, _sessionSyncMessagesPath(sessionId));
    try {
      final response = await _client
          .put(
            uri,
            headers: _jsonHeaders(),
            body: jsonEncode({
              'messages': messages.map(_messageToApiJson).toList(),
            }),
          )
          .timeout(const Duration(seconds: 20));
      _decodeJson(response);
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('同步聊天消息超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天消息接口连接失败：${error.message}');
    }
  }

  Future<void> _deleteSessionRemote(String baseUrl, String sessionId) async {
    final uri = _buildUri(baseUrl, _sessionItemPath(sessionId));
    try {
      final response = await _client
          .delete(uri, headers: _jsonHeaders())
          .timeout(const Duration(seconds: 20));
      _decodeJson(response);
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const ChatRepositoryException('删除聊天会话超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天会话接口连接失败：${error.message}');
    }
  }

  Future<void> _postWithoutBody(Uri uri) async {
    try {
      final response = await _client
          .post(uri, headers: _jsonHeaders(), body: jsonEncode(const {}))
          .timeout(const Duration(seconds: 20));
      _decodeJson(response);
    } on SocketException {
      throw ChatRepositoryException('没有连接到聊天后端，请确认服务已启动：${uri.origin}');
    } on TimeoutException {
      throw const ChatRepositoryException('清空聊天会话超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天会话接口连接失败：${error.message}');
    }
  }

  Future<void> _persistSessions(List<ChatSessionSummary> sessions) async {
    await AppPrefs.instance.setString(
      _sessionsKey,
      jsonEncode(sessions.map((session) => session.toJson()).toList()),
    );
  }

  Future<void> _persistMessages(String sessionId, List<Message> messages) async {
    await AppPrefs.instance.setString(
      '$_messagesPrefix$sessionId',
      jsonEncode(messages.map((message) => message.toJson()).toList()),
    );
  }

  Future<void> _persistCurrentSessionId(String sessionId) async {
    await AppPrefs.instance.setString(_currentSessionKey, sessionId);
  }

  List<Message>? _readLocalMessages(String sessionId) {
    final raw = AppPrefs.instance.getString('$_messagesPrefix$sessionId');
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return (jsonDecode(raw) as List<dynamic>)
        .map((item) => Message.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  ChatSessionSummary? _readLocalSession(String sessionId) {
    final raw = AppPrefs.instance.getString(_sessionsKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final sessions = (jsonDecode(raw) as List<dynamic>)
        .map(
          (item) => ChatSessionSummary.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
    for (final session in sessions) {
      if (session.id == sessionId) {
        return session;
      }
    }
    return null;
  }

  String _resolveSessionTitle({
    required String sessionId,
    required List<Message> messages,
  }) {
    final existingSession = _readLocalSession(sessionId);
    if (existingSession != null && !_isDefaultTitle(existingSession.title)) {
      return existingSession.title;
    }

    for (final message in messages) {
      if (!message.isUser) {
        continue;
      }
      final content = message.content.trim();
      if (content.isEmpty) {
        continue;
      }
      return content.length <= 20 ? content : '${content.substring(0, 20)}...';
    }
    return '新的聊天';
  }

  bool _isDefaultTitle(String title) {
    return title == '新的聊天' || title.startsWith('新的聊天 ');
  }

  String? _buildHistoryHint(List<Message> history) {
    final latestMessages = history.reversed.take(6).toList().reversed;
    final lines = <String>[];
    for (final message in latestMessages) {
      final content = message.content.trim();
      if (content.isEmpty) {
        continue;
      }
      final role = message.isUser ? '用户' : '陪伴';
      lines.add('$role: $content');
    }
    if (lines.isEmpty) {
      return null;
    }
    return lines.join('\n');
  }

  Stream<Map<String, dynamic>> _parseSseEvents(Stream<List<int>> source) async* {
    await for (final line in source
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) {
        continue;
      }
      final payload = trimmed.substring(5).trim();
      if (payload.isEmpty) {
        continue;
      }
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        yield decoded;
      } else if (decoded is Map) {
        yield Map<String, dynamic>.from(decoded);
      }
    }
  }

  dynamic _decodeJson(http.Response response) {
    if (response.statusCode == 401) {
      throw const ChatRepositoryException('后端鉴权失败，请检查 Bearer Token 配置。');
    }
    if (response.statusCode >= 500) {
      throw ChatRepositoryException('后端服务暂时异常（${response.statusCode}），请稍后再试。');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ChatRepositoryException(
        '聊天接口请求失败（${response.statusCode}）：${_compactError(response.body)}',
      );
    }
    if (response.body.trim().isEmpty) {
      return const <String, dynamic>{};
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Map<String, dynamic> _decodeJsonMap(http.Response response) {
    final decoded = _decodeJson(response);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw const ChatRepositoryException('聊天接口返回的数据格式不正确。');
  }

  ChatSessionSummary _mapSession(Map<String, dynamic> json) {
    return ChatSessionSummary(
      id: json['id'] as String,
      title: json['title'] as String? ?? '新的聊天',
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ?? DateTime.now(),
      preview: json['preview'] as String? ?? '',
      messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
    );
  }

  Message _mapMessage(Map<String, dynamic> json) {
    final msgType = (json['msg_type'] as String? ?? 'chat').trim().toLowerCase();
    final status = (json['status'] as String? ?? 'done').trim();
    final planCard = json['plan_card'];
    return Message(
      id: json['id'] as String,
      role: (json['role'] as String? ?? 'assistant') == 'user'
          ? MessageRole.user
          : MessageRole.assistant,
      content: json['content'] as String? ?? '',
      time: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
      type: switch (msgType) {
        'diary' => MessageType.diary,
        'plan' => MessageType.planCard,
        'feedback' => MessageType.feedback,
        _ => MessageType.chat,
      },
      status: _messageStatusFromApi(status),
      planCard: planCard is Map
          ? PlanCardData.fromJson(Map<String, dynamic>.from(planCard))
          : null,
    );
  }

  Map<String, dynamic> _messageToApiJson(Message message) {
    return {
      'id': message.id,
      'role': message.isUser ? 'user' : 'assistant',
      'content': message.content,
      'msg_type': _messageTypeToApi(message.type),
      'status': _messageStatusToApi(message.status),
      'plan_card': message.planCard?.toJson(),
      'created_at': message.time.toIso8601String(),
    };
  }

  String _messageTypeToApi(MessageType type) {
    return switch (type) {
      MessageType.chat => 'chat',
      MessageType.diary => 'diary',
      MessageType.planCard => 'plan',
      MessageType.feedback => 'feedback',
    };
  }

  String _messageStatusToApi(MessageStatus status) {
    return status.name;
  }

  MessageStatus _messageStatusFromApi(String value) {
    try {
      return MessageStatus.values.byName(value.trim().toLowerCase());
    } catch (_) {
      return MessageStatus.done;
    }
  }

  String _sessionItemPath(String sessionId) {
    return ApiPaths.chatSessionItem.replaceFirst('{id}', sessionId);
  }

  String _sessionMessagesPath(String sessionId) {
    return ApiPaths.chatSessionMessages.replaceFirst('{id}', sessionId);
  }

  String _sessionSyncMessagesPath(String sessionId) {
    return ApiPaths.chatSessionSyncMessages.replaceFirst('{id}', sessionId);
  }

  String _sessionClearPath(String sessionId) {
    return ApiPaths.chatSessionClear.replaceFirst('{id}', sessionId);
  }

  String _compactError(String detail) {
    final trimmed = detail.trim();
    if (trimmed.isEmpty) {
      return '未返回详细错误信息';
    }
    if (trimmed.length <= 120) {
      return trimmed;
    }
    return '${trimmed.substring(0, 120)}...';
  }
}
