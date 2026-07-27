import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/constants/api_paths.dart';
import '../../../core/constants/app_clock.dart';
import '../../../core/network/backend_base_url.dart';
import '../../../core/storage/app_prefs.dart';
import '../../chat/domain/message.dart';
import '../../settings/data/settings_repository.dart';
import '../domain/plan_item.dart';
import 'plan_repository.dart';

/// 计划接口仓储：负责计划列表、编辑操作和自然语言解析。
class ApiPlanRepository implements PlanRepository {
  static const _timelineCachePrefix = 'plan.timeline.';

  ApiPlanRepository({
    required SettingsRepository settingsRepository,
    http.Client? client,
  }) : this._(settingsRepository, client ?? http.Client());

  ApiPlanRepository._(this._settingsRepository, this._client);

  final SettingsRepository _settingsRepository;
  final http.Client _client;
  String? _cachedBaseUrl;
  String? _cachedBaseUrlIssue;
  DateTime? _baseUrlResolvedAt;

  @override
  Future<List<PlanItem>> listTimeline(DateTime date) async {
    final cacheKey = _timelineCacheKey(date);
    final cached = _readCachedTimeline(cacheKey);
    if (cached != null) {
      return cached;
    }

    final body = await _getJsonList(
      ApiPaths.planList,
      queryParameters: {'date': _formatDate(date)},
    );
    final items = body.map(_mapPlanItem).toList()
      ..sort(
        (left, right) => left.scheduledTime.compareTo(right.scheduledTime),
      );
    await _persistTimelineCache(cacheKey, items);
    return items;
  }

  @override
  Future<PlanItem> createPlan({required PlanDraft draft}) async {
    final body = await _postJson(ApiPaths.planCreate, {
      'title': draft.title.trim(),
      'detail': draft.detail?.trim(),
      'scheduled_time': _formatDateTime(draft.scheduledTime),
      'priority': draft.priority,
      'notify_enabled': draft.notifyEnabled,
    });
    final created = _mapPlanItem(body);
    await _clearTimelineCaches();
    return created;
  }

  @override
  Future<PlanItem> updateStatus({
    required String id,
    required PlanStatus status,
  }) async {
    final body = await _patchJson(_planItemPath(id), {'status': status.name});
    final updated = _mapPlanItem(_extractPlanBody(body));
    await _clearTimelineCaches();
    return updated;
  }

  @override
  Future<PlanItem> updatePlan({required PlanItem item}) async {
    final body = await _putJson(_planItemPath(item.id), {
      'title': item.title.trim(),
      'detail': item.detail?.trim(),
      'scheduled_time': _formatDateTime(item.scheduledTime),
      'priority': item.priority,
      'status': item.status.name,
      'notify_enabled': item.notifyEnabled,
    });
    final updated = _mapPlanItem(body);
    await _clearTimelineCaches();
    return updated;
  }

  @override
  Future<PlanItem> updateNotificationPreference({
    required String id,
    required bool notifyEnabled,
  }) async {
    final body = await _patchJson(_planItemPath(id), {
      'notify_enabled': notifyEnabled,
    });
    final updated = _mapPlanItem(_extractPlanBody(body));
    await _clearTimelineCaches();
    return updated;
  }

  @override
  Future<void> deletePlan(String id) async {
    await _delete(_planItemPath(id));
    await _clearTimelineCaches();
  }

  @override
  Future<PlanCardData> parseNaturalLanguage(String input) async {
    final body = await _postJson(ApiPaths.planParse, {'content': input.trim()});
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
    await _clearTimelineCaches();
    return created;
  }

  String _timelineCacheKey(DateTime date) =>
      '$_timelineCachePrefix${_formatDate(date)}';

  List<PlanItem>? _readCachedTimeline(String key) {
    final raw = AppPrefs.instance.getString(key);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return (jsonDecode(raw) as List<dynamic>)
        .map(
          (item) => PlanItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList()
      ..sort(
        (left, right) => left.scheduledTime.compareTo(right.scheduledTime),
      );
  }

  Future<void> _persistTimelineCache(String key, List<PlanItem> items) async {
    await AppPrefs.instance.setString(
      key,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> _clearTimelineCaches() async {
    final keys = AppPrefs.instance
        .getKeys()
        .where((key) => key.startsWith(_timelineCachePrefix))
        .toList();
    for (final key in keys) {
      await AppPrefs.instance.remove(key);
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload,
  ) {
    return _sendJson(method: 'POST', path: path, payload: payload);
  }

  Future<Map<String, dynamic>> _putJson(
    String path,
    Map<String, dynamic> payload,
  ) {
    return _sendJson(method: 'PUT', path: path, payload: payload);
  }

  Future<Map<String, dynamic>> _patchJson(
    String path,
    Map<String, dynamic> payload,
  ) {
    return _sendJson(method: 'PATCH', path: path, payload: payload);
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
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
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
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: queryParameters);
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
    final now = DateTime.now();
    if (_baseUrlResolvedAt != null &&
        now.difference(_baseUrlResolvedAt!) < const Duration(seconds: 5)) {
      if (_cachedBaseUrlIssue != null) {
        throw PlanRepositoryException(_cachedBaseUrlIssue!);
      }
      if (_cachedBaseUrl != null) {
        return _cachedBaseUrl!;
      }
      throw const PlanRepositoryException('还没有配置后端地址，请先在“我的”页面填写接口地址。');
    }

    final profile = await _settingsRepository.loadProfile();
    final issue = validateBackendBaseUrl(profile.apiBaseUrl);
    _cachedBaseUrlIssue = issue;
    _cachedBaseUrl = normalizeBackendBaseUrl(profile.apiBaseUrl);
    _baseUrlResolvedAt = now;
    if (issue != null) {
      throw PlanRepositoryException(issue);
    }
    if (_cachedBaseUrl == null) {
      throw const PlanRepositoryException('还没有配置后端地址，请先在“我的”页面填写接口地址。');
    }
    return _cachedBaseUrl!;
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
      throw PlanRepositoryException('计划服务暂时异常（${response.statusCode}），请稍后再试。');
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
      id:
          json['id'] as String? ??
          'plan-${DateTime.now().microsecondsSinceEpoch}',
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
    return '$date'
        'T$hour:$minute';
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
