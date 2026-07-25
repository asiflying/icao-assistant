import 'dart:io';

import 'package:flutter/material.dart';

/// Material 3 主题配置
///
/// 支持动态取色（Android 12+）和固定种子色回退。
///
/// 字体策略：
/// - Android / iOS：不指定自定义字体，全局跟随系统字体（保持原样）。
/// - Windows：由于 Flutter 在 Windows 上没有默认中文字体，会按 glyph 分别回退到
///   不同系统字体族，导致同一行中文里部分字加粗、部分字不加粗（粗细不均）。
///   因此 Windows 端统一使用「微软雅黑 / Microsoft YaHei」，并把字重归一化为只保留
///   w400 (normal) 与 w700 (bold) 两档——微软雅黑本身只有 Regular 和 Bold 两个字重，
///   中间字重（如 w500）会继续触发回退而产生不均问题。
class AppTheme {
  AppTheme._();

  /// Windows 端统一使用的中文字体族。
  static const String _windowsFontFamily = 'Microsoft YaHei';

  /// 浅色主题
  ///
  /// [lightDynamic] 为 Android 12+ 系统动态颜色，为 null 时回退到蓝色种子色。
  static ThemeData lightTheme(ColorScheme? lightDynamic) {
    final colorScheme = lightDynamic ?? ColorScheme.fromSeed(seedColor: Colors.blue);
    final isWindows = Platform.isWindows;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      brightness: Brightness.light,
      // 仅 Windows 指定字体族，Android/iOS 保持跟随系统字体
      fontFamily: isWindows ? _windowsFontFamily : null,
      // 仅 Windows 应用归一化字重的文本主题
      textTheme: isWindows ? _windowsTextTheme(Brightness.light) : null,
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
    final isWindows = Platform.isWindows;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      brightness: Brightness.dark,
      // 仅 Windows 指定字体族，Android/iOS 保持跟随系统字体
      fontFamily: isWindows ? _windowsFontFamily : null,
      // 仅 Windows 应用归一化字重的文本主题
      textTheme: isWindows ? _windowsTextTheme(Brightness.dark) : null,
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

  /// 生成 Windows 端专用的归一化文本主题。
  ///
  /// 基于 [Typography.material2021] 在 Windows 平台下的 [Typography.black]/[Typography.white]
  /// 文本主题，应用微软雅黑字体族，并把所有命名样式的字重归一化为
  /// [FontWeight.normal] (w400) 或 [FontWeight.bold] (w700)。
  static TextTheme _windowsTextTheme(Brightness brightness) {
    final typography = Typography.material2021(platform: TargetPlatform.windows);
    final base = brightness == Brightness.dark ? typography.white : typography.black;
    // 先应用字体族，再对带字体族的样式做字重归一化，
    // 否则 copyWith 会覆盖掉 apply 写入的 fontFamily。
    final applied = base.apply(fontFamily: _windowsFontFamily);
    return applied.copyWith(
      displayLarge: _normalizeWeight(applied.displayLarge),
      displayMedium: _normalizeWeight(applied.displayMedium),
      displaySmall: _normalizeWeight(applied.displaySmall),
      headlineLarge: _normalizeWeight(applied.headlineLarge),
      headlineMedium: _normalizeWeight(applied.headlineMedium),
      headlineSmall: _normalizeWeight(applied.headlineSmall),
      titleLarge: _normalizeWeight(applied.titleLarge),
      titleMedium: _normalizeWeight(applied.titleMedium),
      titleSmall: _normalizeWeight(applied.titleSmall),
      bodyLarge: _normalizeWeight(applied.bodyLarge),
      bodyMedium: _normalizeWeight(applied.bodyMedium),
      bodySmall: _normalizeWeight(applied.bodySmall),
      labelLarge: _normalizeWeight(applied.labelLarge),
      labelMedium: _normalizeWeight(applied.labelMedium),
      labelSmall: _normalizeWeight(applied.labelSmall),
    );
  }

  /// 字重归一化：仅保留 normal (w400) 与 bold (w700) 两档。
  ///
  /// - 字重为 null 或 <= w400：归并为 [FontWeight.normal]。
  /// - 字重 >= w500：归并为 [FontWeight.bold]。
  ///
  /// 这样配合微软雅黑（仅 Regular/Bold 两个字重）即可彻底避免回退导致的粗细不均。
  static TextStyle? _normalizeWeight(TextStyle? style) {
    if (style == null) return null;
    final weight = style.fontWeight ?? FontWeight.normal;
    final normalized = weight.value >= FontWeight.w500.value
        ? FontWeight.bold
        : FontWeight.normal;
    return style.copyWith(fontWeight: normalized);
  }
}
