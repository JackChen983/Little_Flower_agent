import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/constants/api_paths.dart';
import '../../../core/constants/app_clock.dart';
import '../../settings/data/settings_repository.dart';
import '../domain/diary_entry.dart';
import 'diary_repository.dart';

/// 日记接口仓储：负责把月列表、素材写入和生成能力接到后端。
class ApiDiaryRepository implements DiaryRepository {
  ApiDiaryRepository({
    required SettingsRepository settingsRepository,
    http.Client? client,
  })  : _settingsRepository = settingsRepository,
        _client = client ?? http.Client();

  final SettingsRepository _settingsRepository;
  final http.Client _client;

  @override
  Future<List<DiaryEntry>> listByMonth(DateTime month) async {
    final body = await _getJsonList(
      ApiPaths.diaryList,
      queryParameters: {
        'month': _formatMonth(month),
      },
    );
    return body.map(_mapDiaryEntry).toList()
      ..sort((left, right) => right.date.compareTo(left.date));
  }

  @override
  Future<DiaryEntry?> getByDate(DateTime date) async {
    final items = await listByMonth(date);
    for (final item in items) {
      if (_isSameDay(item.date, date)) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<DiaryEntry> addMaterial({
    required DateTime date,
    required String material,
  }) async {
    final body = await _postJson(
      ApiPaths.diaryMaterial,
      {
        'date': _formatDate(date),
        'material': material.trim(),
      },
    );
    return _mapDiaryEntry(body);
  }

  @override
  Future<DiaryEntry> generateDiary(DateTime date) async {
    final body = await _postJson(
      ApiPaths.diaryGenerate,
      {
        'date': _formatDate(date),
      },
    );
    return _mapDiaryEntry(body);
  }

  @override
  Future<DiaryEntry> regenerateDiary({
    required String id,
    required DiaryWritingStyle style,
  }) async {
    final entry = await _findById(id);
    if (entry == null) {
      throw const DiaryRepositoryException('没有找到要重写的日记。');
    }

    final body = await _postJson(
      ApiPaths.diaryRegenerate,
      {
        'date': _formatDate(entry.date),
        'style': _mapStyle(style),
      },
    );
    return _mapDiaryEntry(body);
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload,
  ) async {
    final baseUrl = await _resolveBaseUrl();
    final uri = Uri.parse('$baseUrl$path');
    try {
      final response = await _client
          .post(
            uri,
            headers: _jsonHeaders(),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 20));
      return _decodeJsonMap(response);
    } on SocketException {
      throw DiaryRepositoryException('没有连接到日记后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const DiaryRepositoryException('日记接口响应超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw DiaryRepositoryException('日记接口连接失败：${error.message}');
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
        throw const DiaryRepositoryException('日记接口返回的数据格式不正确。');
      }
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } on SocketException {
      throw DiaryRepositoryException('没有连接到日记后端，请确认服务已启动：$baseUrl');
    } on TimeoutException {
      throw const DiaryRepositoryException('日记列表读取超时了，请稍后再试。');
    } on http.ClientException catch (error) {
      throw DiaryRepositoryException('日记接口连接失败：${error.message}');
    }
  }

  Future<DiaryEntry?> _findById(String id) async {
    final anchor = AppClock.today;
    for (var offset = 0; offset < 12; offset++) {
      final month = DateTime(anchor.year, anchor.month - offset);
      final items = await listByMonth(month);
      for (final item in items) {
        if (item.id == id) {
          return item;
        }
      }
    }
    return null;
  }

  Future<String> _resolveBaseUrl() async {
    final profile = await _settingsRepository.loadProfile();
    final normalized = _normalizeBaseUrl(profile.apiBaseUrl);
    if (normalized == null) {
      throw const DiaryRepositoryException('还没有配置后端地址，请先在“我的”页面填写接口地址。');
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
      throw const DiaryRepositoryException('后端鉴权失败，请检查 Bearer Token 配置。');
    }
    if (response.statusCode >= 500) {
      throw DiaryRepositoryException(
        '日记服务暂时异常（${response.statusCode}），请稍后再试。',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DiaryRepositoryException(
        '日记接口请求失败（${response.statusCode}）：${_extractError(response.body)}',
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
    throw const DiaryRepositoryException('日记接口返回的数据格式不正确。');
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

  DiaryEntry _mapDiaryEntry(Map<String, dynamic> json) {
    return DiaryEntry(
      id: json['id'] as String,
      date: DateTime.parse(json['date'] as String),
      rawContent: json['raw_content'] as String? ?? '',
      polishedContent: json['polished_content'] as String? ?? '',
      moodTag: json['mood_tag'] as String? ?? '待整理',
      moodScore: (json['mood_score'] as num?)?.toInt() ?? 3,
    );
  }

  String _mapStyle(DiaryWritingStyle style) {
    return switch (style) {
      DiaryWritingStyle.concise => 'concise',
      DiaryWritingStyle.delicate => 'delicate',
      DiaryWritingStyle.personal => 'personal',
    };
  }

  String _formatMonth(DateTime month) {
    final year = month.year.toString().padLeft(4, '0');
    final value = month.month.toString().padLeft(2, '0');
    return '$year-$value';
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  bool _isSameDay(DateTime left, DateTime right) {
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }
}
