import 'package:flutter/material.dart';

/// 预设的主题风格枚举，便于前端和设置页统一切换不同配色方案。
enum AppThemeStyle {
  warm(
    key: 'warm',
    label: '暖杏',
    description: '柔和陪伴',
    palette: AppThemePalette(
      primary: Color(0xFFFF9E7D),
      background: Color(0xFFFAF6F2),
      secondary: Color(0xFF8FAF9F),
      surface: Color(0xFFFFFCF9),
      assistantBubble: Colors.white,
      userBubble: Color(0xFFFFB194),
      textPrimary: Color(0xFF3B342F),
    ),
  ),
  forest(
    key: 'forest',
    label: '森语',
    description: '清爽安静',
    palette: AppThemePalette(
      primary: Color(0xFF5D9C86),
      background: Color(0xFFF2F7F4),
      secondary: Color(0xFF9AB59F),
      surface: Color(0xFFFCFEFC),
      assistantBubble: Colors.white,
      userBubble: Color(0xFFCFE8DD),
      textPrimary: Color(0xFF2D4037),
    ),
  ),
  twilight(
    key: 'twilight',
    label: '暮蓝',
    description: '冷静克制',
    palette: AppThemePalette(
      primary: Color(0xFF6E86D6),
      background: Color(0xFFF3F5FB),
      secondary: Color(0xFF8DA0B8),
      surface: Color(0xFFFEFEFF),
      assistantBubble: Colors.white,
      userBubble: Color(0xFFD9E2FB),
      textPrimary: Color(0xFF2D3550),
    ),
  ),
  blossom(
    key: 'blossom',
    label: '樱雾',
    description: '轻盈细腻',
    palette: AppThemePalette(
      primary: Color(0xFFE58DA8),
      background: Color(0xFFFFF4F7),
      secondary: Color(0xFFC9A6AE),
      surface: Color(0xFFFFFCFD),
      assistantBubble: Colors.white,
      userBubble: Color(0xFFF7D6E0),
      textPrimary: Color(0xFF4B3440),
    ),
  );

  const AppThemeStyle({
    required this.key,
    required this.label,
    required this.description,
    required this.palette,
  });

  final String key;
  final String label;
  final String description;
  final AppThemePalette palette;

  /// 根据本地存储的 key 还原主题，兜底回到默认暖杏风格。
  static AppThemeStyle fromKey(String? key) {
    return AppThemeStyle.values.firstWhere(
      (style) => style.key == key,
      orElse: () => AppThemeStyle.warm,
    );
  }
}

@immutable
/// 自定义主题扩展，集中管理业务里频繁使用的品牌色和气泡色。
class AppThemePalette extends ThemeExtension<AppThemePalette> {
  const AppThemePalette({
    required this.primary,
    required this.background,
    required this.secondary,
    required this.surface,
    required this.assistantBubble,
    required this.userBubble,
    required this.textPrimary,
  });

  final Color primary;
  final Color background;
  final Color secondary;
  final Color surface;
  final Color assistantBubble;
  final Color userBubble;
  final Color textPrimary;

  @override
  AppThemePalette copyWith({
    Color? primary,
    Color? background,
    Color? secondary,
    Color? surface,
    Color? assistantBubble,
    Color? userBubble,
    Color? textPrimary,
  }) {
    return AppThemePalette(
      primary: primary ?? this.primary,
      background: background ?? this.background,
      secondary: secondary ?? this.secondary,
      surface: surface ?? this.surface,
      assistantBubble: assistantBubble ?? this.assistantBubble,
      userBubble: userBubble ?? this.userBubble,
      textPrimary: textPrimary ?? this.textPrimary,
    );
  }

  @override
  AppThemePalette lerp(ThemeExtension<AppThemePalette>? other, double t) {
    if (other is! AppThemePalette) {
      return this;
    }

    return AppThemePalette(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      background: Color.lerp(background, other.background, t) ?? background,
      secondary: Color.lerp(secondary, other.secondary, t) ?? secondary,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      assistantBubble:
          Color.lerp(assistantBubble, other.assistantBubble, t) ??
          assistantBubble,
      userBubble: Color.lerp(userBubble, other.userBubble, t) ?? userBubble,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
    );
  }
}

/// 应用主题工厂：基于选中的风格输出 Material 主题。
class AppTheme {
  static ThemeData lightTheme(AppThemeStyle style) {
    final palette = style.palette;
    final base = ColorScheme.fromSeed(
      seedColor: palette.primary,
      brightness: Brightness.light,
    );
    final baseTextTheme = Typography.blackMountainView;
    final textTheme = baseTextTheme
        .copyWith(
          headlineSmall: baseTextTheme.headlineSmall?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w700,
          ),
          titleLarge: baseTextTheme.titleLarge?.copyWith(
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: baseTextTheme.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
          titleSmall: baseTextTheme.titleSmall?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: baseTextTheme.bodyLarge?.copyWith(
            fontSize: 17,
            height: 1.5,
          ),
          bodyMedium: baseTextTheme.bodyMedium?.copyWith(
            fontSize: 15.5,
            height: 1.5,
          ),
          bodySmall: baseTextTheme.bodySmall?.copyWith(
            fontSize: 13.5,
            height: 1.45,
          ),
          labelLarge: baseTextTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          labelMedium: baseTextTheme.labelMedium?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          labelSmall: baseTextTheme.labelSmall?.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        )
        .apply(
          bodyColor: palette.textPrimary,
          displayColor: palette.textPrimary,
        );

    final colorScheme = base.copyWith(
      primary: palette.primary,
      secondary: palette.secondary,
      surface: palette.surface,
      onSurface: palette.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.background,
      textTheme: textTheme,
      extensions: [palette],
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.primary.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? palette.textPrimary
                : palette.textPrimary.withValues(alpha: 0.7),
          );
        }),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide.none,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surface,
        hintStyle: TextStyle(
          fontSize: 15,
          color: palette.textPrimary.withValues(alpha: 0.5),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: palette.primary.withValues(alpha: 0.4)),
        ),
      ),
    );
  }

  /// 从上下文中安全取出扩展色板，避免页面里重复判断空值。
  static AppThemePalette colorsOf(BuildContext context) {
    return Theme.of(context).extension<AppThemePalette>() ??
        AppThemeStyle.warm.palette;
  }
}
