import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/storage/app_prefs.dart';

/// 应用入口：先初始化本地偏好存储，再挂载全局 Provider 容器。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPrefs.init();
  runApp(const ProviderScope(child: CompanionApp()));
}
