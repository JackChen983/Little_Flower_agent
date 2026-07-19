import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/settings/application/settings_provider.dart';
import 'router.dart';
import 'theme.dart';

/// 根应用组件：统一接入路由、主题和设置态。
class CompanionApp extends ConsumerWidget {
  const CompanionApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final profile = ref.watch(companionProfileProvider);
    final style = AppThemeStyle.fromKey(profile?.themeStyleKey);

    return MaterialApp.router(
      title: '智能陪伴',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(style),
      routerConfig: router,
    );
  }
}
