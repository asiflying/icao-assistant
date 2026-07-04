import 'package:flutter/material.dart';

/// Material 3 主题配置
///
/// 支持动态取色（Android 12+）和固定种子色回退。
/// 不指定自定义字体，全局跟随系统字体。
class AppTheme {
  AppTheme._();

  /// 浅色主题
  ///
  /// [lightDynamic] 为 Android 12+ 系统动态颜色，为 null 时回退到蓝色种子色。
  static ThemeData lightTheme(ColorScheme? lightDynamic) {
    final colorScheme = lightDynamic ?? ColorScheme.fromSeed(seedColor: Colors.blue);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      brightness: Brightness.light,
      // 不指定自定义字体，跟随系统字体
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        surfaceTintColor: colorScheme.surfaceTint,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colorScheme.primary,
        inactiveTrackColor: colorScheme.surfaceContainerHighest,
        thumbColor: colorScheme.primary,
        overlayColor: colorScheme.primary.withValues(alpha: 0.12),
      ),
    );
  }

  /// 深色主题
  ///
  /// [darkDynamic] 为 Android 12+ 系统动态颜色，为 null 时回退到蓝色种子色。
  static ThemeData darkTheme(ColorScheme? darkDynamic) {
    final colorScheme = darkDynamic ??
        ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.dark);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      brightness: Brightness.dark,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        surfaceTintColor: colorScheme.surfaceTint,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colorScheme.primary,
        inactiveTrackColor: colorScheme.surfaceContainerHighest,
        thumbColor: colorScheme.primary,
        overlayColor: colorScheme.primary.withValues(alpha: 0.12),
      ),
    );
  }
}
