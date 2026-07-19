import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/constants/api_paths.dart';
import '../../settings/data/settings_repository.dart';
import '../domain/chat_mode.dart';
import '../domain/message.dart';
import 'chat_repository.dart';
import 'mock_chat_repository.dart';

/// 聊天接口仓储：优先走后端流式接口，并把错误明确反馈给上层页面。
class ApiChatRepository extends MockChatRepository {
  ApiChatRepository({
    required SettingsRepository settingsRepository,
    http.Client? client,
  })  : _settingsRepository = settingsRepository,
        _client = client ?? http.Client();

  final SettingsRepository _settingsRepository;
  final http.Client _client;

  @override
  Stream<String> streamReply({
    required String sessionId,
    required String input,
    required ChatMode mode,
    required List<Message> history,
    required ChatReplyContext context,
  }) async* {
    final profile = await _settingsRepository.loadProfile();
    final baseUrl = _normalizeBaseUrl(profile.apiBaseUrl);
    if (baseUrl == null) {
      throw const ChatRepositoryException('还没有配置后端地址，请先在“我的”页面填写接口地址。');
    }

    final request = http.Request(
      'POST',
      Uri.parse('$baseUrl${ApiPaths.chatStream}'),
    )
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
        'Authorization': 'Bearer ${ApiPaths.defaultBearerToken}',
      })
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
      throw ChatRepositoryException(
        '没有连接到聊天后端，请确认服务已启动：$baseUrl',
      );
    } on TimeoutException {
      throw const ChatRepositoryException('聊天接口响应超时了，可以稍后重试一次。');
    } on http.ClientException catch (error) {
      throw ChatRepositoryException('聊天接口连接失败：${error.message}');
    } catch (error) {
      throw ChatRepositoryException('聊天接口调用失败：$error');
    }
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
