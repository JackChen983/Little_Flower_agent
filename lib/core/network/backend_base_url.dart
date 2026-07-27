import 'package:flutter/foundation.dart';

const kBackendExampleUrl = 'http://192.168.1.19:8001';

String? normalizeBackendBaseUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return null;
  }

  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  return uri.toString().endsWith('/')
      ? uri.toString().substring(0, uri.toString().length - 1)
      : uri.toString();
}

String? validateBackendBaseUrl(String raw) {
  final normalized = normalizeBackendBaseUrl(raw);
  if (normalized == null) {
    return null;
  }

  final uri = Uri.tryParse(normalized);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return '接口地址格式不正确，请填写完整地址，例如 $kBackendExampleUrl';
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    return '接口地址只支持 http 或 https，例如 $kBackendExampleUrl';
  }
  if (_isLoopbackHost(uri.host) && _isMobileAppRuntime()) {
    return '当前地址使用了 localhost/127.0.0.1。真机和 release 包会把它当成手机本机，请改成电脑局域网 IP；Android 模拟器可用 http://10.0.2.2:8001。';
  }

  return null;
}

bool _isLoopbackHost(String host) {
  final normalized = host.trim().toLowerCase();
  return normalized == 'localhost' || normalized == '127.0.0.1' || normalized == '::1';
}

bool _isMobileAppRuntime() {
  if (kIsWeb) {
    return false;
  }
  return defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
}
