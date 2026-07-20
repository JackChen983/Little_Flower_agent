import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/constants/api_paths.dart';
import '../../../core/constants/app_clock.dart';
import '../../chat/domain/message.dart';
import '../../settings/data/settings_repository.dart';
import '../domain/plan_item.dart';
import 'plan_repository.dart';

/// 计划接口仓储：负责计划列表、编辑操作和自然语言解析。
class ApiPlanRepository implements PlanRepository {
  ApiPlanRepository({
    required SettingsRepository settingsRepository,
    http.Client? client,
  })  : _settingsRepository = settingsRepository,
        _client = client ?? http.Client();

  final SettingsRepository _settingsRepository;
  final http.Client _client;

  @override
  Future<List<PlanItem>> listTimeline(DateTime date) async {
    final body = await _getJsonList(
      ApiPaths.planList,
      queryParameters: {
        'date': _formatDate(date),
      },
    );
    return body.map(_mapPlanItem).toList()
      ..sort((left, right) => left.scheduledTime.compareTo(right.scheduledTime));
  }

  @override
  Future<PlanItem> createPlan({
    required PlanDraft draft,
  }) async {
    final body = await _postJson(
      ApiPaths.planCreate,
      {
        'title': draft.title.trim(),
        'detail': draft.detail?.trim(),
        'scheduled_time': _formatDateTime(draft.scheduledTime),
        'priority': draft.priority,
        'notify_enabled': draft.notifyEnabled,
      },
    );
    return _mapPlanItem(body);
  }

  @override
  Future<PlanItem> updateStatus({
    required String id,
    required PlanStatus status,
  }) async {
    final body = await _patchJson(
      _planItemPath(id),
      {
        'status': status.name,
      },
    );
    return _mapPlanItem(_extractPlanBody(body));
  }

  @override
  Future<PlanItem> updatePlan({
    required PlanItem item,
  }) async {
    final body = await _putJson(
      _planItemPath(item.id),
      {
        'title': item.title.trim(),
        'detail': item.detail?.trim(),
        'scheduled_time': _formatDateTime(item.scheduledTime),
        'priority': item.priority,
        'status': item.status.name,
        'notify_enabled': item.notifyEnabled,
      },
    );
    return _mapPlanItem(body);
  }

  @override
  Future<PlanItem> updateNotificationPreference({
    required String id,
    required bool notifyEnabled,
  }) async {
    final body = await _patchJson(
      _planItemPath(id),
      {
        'notify_enabled': notifyEnabled,
      },
    );
    return _mapPlanItem(_extractPlanBody(body));
  }

  @override
  Future<void> deletePlan(String id) async {
    await _delete(_planItemPath(id));
  }

  @override
  Future<PlanCardData> parseNaturalLanguage(String input) async {
    final body = await _postJson(
      ApiPaths.planParse,
      {
        'content': input.trim(),
      },
    );
    final plans = (body['plans'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => _mapPlanItem(Map<String, dynamic>.from(item)))
        .toList();
    final title = plans.isEmpty
        ? (input.length > 14 ? '${input.substring(0, 14)}...' : input)
        : plans.first.title;
    return PlanCardData(
      title: title.isEmpty ? '今天的小计划' : title,
      subtitle: body['reply'] as String? ?? '我先帮你拆了一版，看看哪一步更适合先开始。',
      tasks: plans
          .map(
            (item) => PlanTask(
              title: item.title,
              timeLabel: _formatCardTime(item.scheduledTime),
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<PlanItem>> acceptPlanCard(PlanCardData planCard) async {
    final created = <PlanItem>[];
    for (final task in planCard.tasks) {
      created.add(
        await createPlan(
          draft: PlanDraft(
            title: task.title,
            detail: null,
            scheduledTime: _parseTaskTime(task.timeLabel),
            priority: 2,
            notifyEnabled: true,
          ),
        ),
      );
    }
    return created;
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload,
  ) {
    return _sendJson(
      method: 'POST',
      path: path,
      payload: payload,
    );
  }

  Future<Map<String, dynamic>> _putJson(
    String path,
    Map<String, dynamic> payload,
  ) {
    return _sendJson(
      method: 'PUT',
      path: path,
      payload: payload,
    );
  }

  Future<Map<String, dynamic>> _patchJson(
    String path,
    Map<String, dynamic> payload,
  ) {
    return _sendJson(
      method: 'PATCH',
      path: path,
      payload: payload,
    );
  }

  Future<Map<String, dynamic>> _sendJson({
    required String method,
    required String path,
    required Map<String, dynamic> payload,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll(_jsonHeaders())
      ..body = jsonEncode(payload);
    try {
      final streamed = await _client.send(request).timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamed);
      return _decodeJsonMap(response);
    } on SocketException {
      throw PlanRepositoryException('没有连接到计划后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const PlanRepositoryException('计划接口响应超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw PlanRepositoryException('计划接口连接失败：${error.message}');
    }
  }

  Future<List<Map<String, dynamic>>> _getJsonList(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: queryParameters);
    try {
      final response = await _client
          .get(uri, headers: _jsonHeaders())
          .timeout(const Duration(seconds: 20));
      final decoded = _decodeJson(response);
      if (decoded is! List) {
        throw const PlanRepositoryException('计划接口返回的数据格式不正确。');
      }
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } on SocketException {
      throw PlanRepositoryException('没有连接到计划后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const PlanRepositoryException('计划列表读取超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw PlanRepositoryException('计划接口连接失败：${error.message}');
    }
  }

  Future<void> _delete(String path) async {
    final baseUrl = await _resolveBaseUrl();
    final uri = Uri.parse('$baseUrl$path');
    try {
      final response = await _client
          .delete(uri, headers: _jsonHeaders())
          .timeout(const Duration(seconds: 20));
      _decodeJson(response);
    } on SocketException {
      throw PlanRepositoryException('没有连接到计划后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const PlanRepositoryException('删除计划超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw PlanRepositoryException('计划接口连接失败：${error.message}');
    }
  }

  Future<String> _resolveBaseUrl() async {
    final profile = await _settingsRepository.loadProfile();
    final normalized = _normalizeBaseUrl(profile.apiBaseUrl);
    if (normalized == null) {
      throw const PlanRepositoryException('还没有配置后端地址，请先在“我的”页面填写接口地址。');
    }
    return normalized;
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

  Map<String, String> _jsonHeaders() {
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer ${ApiPaths.defaultBearerToken}',
    };
  }

  dynamic _decodeJson(http.Response response) {
    if (response.statusCode == 401) {
      throw const PlanRepositoryException('后端鉴权失败，请检查 Bearer Token 配置。');
    }
    if (response.statusCode >= 500) {
      throw PlanRepositoryException(
        '计划服务暂时异常（${response.statusCode}），请稍后再试。',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PlanRepositoryException(
        '计划接口请求失败（${response.statusCode}）：${_extractError(response.body)}',
      );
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
    throw const PlanRepositoryException('计划接口返回的数据格式不正确。');
  }

  Map<String, dynamic> _extractPlanBody(Map<String, dynamic> body) {
    final plan = body['plan'];
    if (plan is Map<String, dynamic>) {
      return plan;
    }
    if (plan is Map) {
      return Map<String, dynamic>.from(plan);
    }
    throw const PlanRepositoryException('计划接口没有返回更新后的计划内容。');
  }

  String _extractError(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '未返回详细错误信息';
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } catch (_) {
      return trimmed;
    }
    return trimmed;
  }

  PlanItem _mapPlanItem(Map<String, dynamic> json) {
    return PlanItem(
      id: json['id'] as String? ?? 'plan-${DateTime.now().microsecondsSinceEpoch}',
      title: json['title'] as String? ?? '未命名计划',
      detail: json['detail'] as String?,
      scheduledTime: _parsePlanDateTime(json['scheduled_time']),
      priority: (json['priority'] as num?)?.toInt() ?? 2,
      status: _parsePlanStatus(json['status'] as String?),
      notifyEnabled: json['notify_enabled'] as bool? ?? true,
    );
  }

  PlanStatus _parsePlanStatus(String? value) {
    try {
      return PlanStatus.values.byName(value?.trim().toLowerCase() ?? 'pending');
    } catch (_) {
      return PlanStatus.pending;
    }
  }

  DateTime _parsePlanDateTime(Object? value) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) {
        return parsed;
      }
    }
    return AppClock.atTime(hour: 19);
  }

  String _planItemPath(String id) {
    return ApiPaths.planItem.replaceFirst('{id}', id);
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  String _formatDateTime(DateTime dateTime) {
    final date = _formatDate(dateTime);
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$date' 'T$hour:$minute';
  }

  String _formatCardTime(DateTime dateTime) {
    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '${dateTime.year}-$month-$day $hour:$minute';
  }

  DateTime _parseTaskTime(String label) {
    final normalized = label.trim();
    if (normalized == '现在') {
      return DateTime(
        AppClock.today.year,
        AppClock.today.month,
        AppClock.today.day,
        18,
        30,
      );
    }
    if (normalized == '完成时') {
      return DateTime(
        AppClock.today.year,
        AppClock.today.month,
        AppClock.today.day,
        21,
      );
    }

    final fullIso = normalized.replaceFirst(' ', 'T');
    try {
      return DateTime.parse(fullIso);
    } catch (_) {
      final base = DateTime(
        AppClock.today.year,
        AppClock.today.month,
        AppClock.today.day,
        19,
      );
      return base;
    }
  }
}
