import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/theme/app_theme.dart';
import 'package:icao_assistant/data/models/theme_settings.dart';

/// 纯黑预设可读性测试（v3.0.1 修订 3）
///
/// 纯黑种子的彩度为 0，`ColorScheme.fromSeed` 会生成中性色阶：
/// 这里断言「primary ≠ surface 且关键对比度达标」，确保正文与按钮
/// 在亮/暗两种模式下都看得清，而不是靠肉眼感觉。
void main() {
  const Color pureBlack = Color(0xFF000000);

  test('纯黑种子在亮色下 primary 与 surface 不同且对比度达标', () {
    final scheme = AppTheme.lightTheme(null, seed: pureBlack).colorScheme;

    expect(scheme.primary, isNot(scheme.surface), reason: '按钮必须能被看见');
    // 中性色阶：三通道相等，不会出现「选了纯黑却变成暗红」
    expect(
      _isAchromatic(scheme.primary),
      isTrue,
      reason: '纯黑种子必须生成无彩色 primary，实测 got ${scheme.primary}',
    );
    expect(
      _contrast(scheme.onSurface, scheme.surface),
      greaterThanOrEqualTo(4.5),
      reason: '正文 vs 背景需达到 WCAG AA',
    );
    expect(
      _contrast(scheme.onPrimary, scheme.primary),
      greaterThanOrEqualTo(4.5),
      reason: 'FilledButton 文字需达到 WCAG AA',
    );
  });

  test('纯黑种子在暗色下 primary 与 surface 不同且对比度达标', () {
    final scheme = AppTheme.darkTheme(null, seed: pureBlack).colorScheme;

    expect(scheme.primary, isNot(scheme.surface));
    expect(_isAchromatic(scheme.primary), isTrue);
    expect(
      _contrast(scheme.onSurface, scheme.surface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(scheme.onPrimary, scheme.primary),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('有彩色预设的行为不受中性色阶分支影响（蔚蓝仍是蓝色系）', () {
    final scheme = AppTheme.lightTheme(
      null,
      seed: presetSeeds.first.color,
    ).colorScheme;
    // 蔚蓝种子生成的 primary 仍是偏蓝（B 通道最大），未被改成中性灰
    final argb = scheme.primary.toARGB32();
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    expect(b, greaterThan(r));
    expect(b, greaterThan(g));
  });

  test('预设共 7 个，最后一个是纯黑', () {
    expect(presetSeeds, hasLength(7));
    expect(presetSeeds.last.name, '纯黑');
    expect(presetSeeds.last.color.toARGB32(), pureBlack.toARGB32());
  });

  test('「跟随系统取色」文案在 label 与 seedLabel 两处一致', () {
    expect(SeedMode.system.label, '跟随系统取色');
    expect(const ThemeSettings().seedLabel, '跟随系统取色');
  });
}

/// WCAG 对比度（1 ~ 21）
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// 是否为无彩色（R/G/B 相等）
bool _isAchromatic(Color color) {
  final argb = color.toARGB32();
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return r == g && g == b;
}
