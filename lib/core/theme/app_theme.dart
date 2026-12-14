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
  /// [seed] 为用户选择的主题色（预设/自定义）：
  /// - 非 null → 优先用 [seed] 生成 [ColorScheme]（此时动态色被忽略）
  /// - null → 保持 v2 行为（动态色优先，否则默认蓝）
  static ThemeData lightTheme(ColorScheme? lightDynamic, {Color? seed}) {
    final colorScheme = seed != null
        ? _seedScheme(seed, Brightness.light)
        : (lightDynamic ?? ColorScheme.fromSeed(seedColor: Colors.blue));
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
  /// [seed] 语义与 [lightTheme] 一致；亮暗两套主题使用**同一 seed**，
  /// 只是 brightness 不同（R-11⑤）。
  static ThemeData darkTheme(ColorScheme? darkDynamic, {Color? seed}) {
    final colorScheme = seed != null
        ? _seedScheme(seed, Brightness.dark)
        : (darkDynamic ??
            ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.dark,
            ));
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

  /// 由用户种子色生成 [ColorScheme]
  ///
  /// 默认走 M3 的 `tonalSpot`；**无彩色种子**（纯黑/灰/纯白，`R == G == B`）
  /// 改用 `fidelity`，原因是实测出来的（v3.0.1 修订「纯黑」预设）：
  /// - `tonalSpot` 会用「源色色相 + 固定 chroma 36」生成 primary，而无彩色
  ///   没有可用色相，`fromSeed(0xFF000000)` 实际得到 `#8C4A60`（暗红），
  ///   与用户选的「纯黑」完全不符，暗色下更是 `#FFB1C8`（粉）。这不是对比度
  ///   问题，而是色相无意义导致的错色。
  /// - `fidelity` 会保留源色本身：纯黑在亮色下 primary 恰为 `#000000`，
  ///   暗色下为中性浅灰 `#C6C6C6`；纯白种子也不会出现「白按钮压白底」
  ///   （亮色 primary 为 `#5D5F5F`）。
  /// - 有彩色种子（全部预设色与用户自定义的彩色）**行为完全不变**。
  static ColorScheme _seedScheme(Color seed, Brightness brightness) {
    return ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: _isAchromatic(seed)
          ? DynamicSchemeVariant.fidelity
          : DynamicSchemeVariant.tonalSpot,
    );
  }

  /// 是否为无彩色（R/G/B 三通道相等：纯黑、灰、纯白）
  static bool _isAchromatic(Color color) {
    final argb = color.toARGB32();
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    return r == g && g == b;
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
