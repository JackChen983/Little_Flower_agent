import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_prefs.dart';

/// 本地演示数据重置服务，用于一键恢复前端 mock 状态。
final localDemoDataServiceProvider = Provider<LocalDemoDataService>((ref) {
  return LocalDemoDataService();
});

class LocalDemoDataService {
  static const _modulePrefixes = [
    'settings.',
    'chat.',
    'plan.',
    'diary.',
  ];

  /// 清空各业务模块的本地缓存，让应用回到初始演示数据。
  Future<void> resetAll() async {
    await AppPrefs.removeKeysWhere((key) {
      return _modulePrefixes.any(key.startsWith);
    });
  }
}
