import 'package:flutter/material.dart';

import 'sentence_model.dart';

/// 主题色来源（R-11）
enum SeedMode {
  /// 跟随系统（Android 12+ 动态取色；低版本回退默认蓝）
  system,

  /// 预设色板
  preset,

  /// 自定义取色
  custom;

  /// 中文标签
  String get label {
    switch (this) {
      case SeedMode.system:
        // 与 [ThemeSettings.seedLabel] 保持完全一致，避免设置页标题与
        // 「当前主题色」提示出现两种叫法（v3.0.1 修订）。
        return '跟随系统取色';
      case SeedMode.preset:
        return '预设色板';
      case SeedMode.custom:
        return '自定义';
    }
  }

  static SeedMode fromString(String? value) {
    return SeedMode.values.firstWhere(
      (item) => item.name == value,
      orElse: () => SeedMode.system,
    );
  }
}

/// 预设主题色（PRD §10：7 色，含中文名）
class PresetSeed {
  /// 展示名称（如「蔚蓝」）
  final String name;

  /// 种子色
  final Color color;

  const PresetSeed({required this.name, required this.color});
}

/// 主题设置（不可变）
///
/// 与既有 [ThemeModePreference]（系统/浅色/深色）**正交**：
/// 亮暗决定明度，种子色决定色相，二者组合出最终 [ThemeData]。
class ThemeSettings {
  /// 亮暗模式偏好
  final ThemeModePreference mode;

  /// 种子色来源
  final SeedMode seedMode;

  /// 种子色（仅 preset / custom 有效）
  final Color? seedColor;

  const ThemeSettings({
    this.mode = ThemeModePreference.system,
    this.seedMode = SeedMode.system,
    this.seedColor,
  });

  /// 需要交给 `AppTheme` 的种子色：跟随系统时为 null（走动态色/默认蓝）
  Color? get effectiveSeed => seedMode == SeedMode.system ? null : seedColor;

  /// 当前主题色的展示文案（设置页副标题）
  String get seedLabel {
    if (seedMode == SeedMode.system) return '跟随系统取色';
    final color = seedColor;
    if (color == null) return seedMode.label;
    final preset = presetSeeds.where((item) => item.color.toARGB32() == color.toARGB32());
    if (preset.isNotEmpty) return preset.first.name;
    final hex = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    return '#$hex';
  }

  ThemeSettings copyWith({
    ThemeModePreference? mode,
    SeedMode? seedMode,
    Color? seedColor,
    bool clearSeed = false,
  }) {
    return ThemeSettings(
      mode: mode ?? this.mode,
      seedMode: seedMode ?? this.seedMode,
      seedColor: clearSeed ? null : (seedColor ?? this.seedColor),
    );
  }
}

/// 7 个预设种子色（PRD §10 指定的十六进制值 + v3.0.1 追加的「纯黑」）
///
/// 「纯黑」是**数据**（用户可选的种子色），不是 UI 硬编码颜色。
/// 无色相种子由 `AppTheme` 走中性色阶分支（`DynamicSchemeVariant.fidelity`）：
/// 亮色下 primary 就是纯黑、暗色下是中性浅灰，正文与按钮对比度都达标
/// （见 `test/core/theme/pure_black_seed_test.dart`）。
const List<PresetSeed> presetSeeds = <PresetSeed>[
  PresetSeed(name: '蔚蓝', color: Color(0xFF2196F3)),
  PresetSeed(name: '松绿', color: Color(0xFF2E7D6F)),
  PresetSeed(name: '暮紫', color: Color(0xFF7B5EA7)),
  PresetSeed(name: '暖橙', color: Color(0xFFE8833A)),
  PresetSeed(name: '玫红', color: Color(0xFFD4517B)),
  PresetSeed(name: '石墨', color: Color(0xFF546E7A)),
  PresetSeed(name: '纯黑', color: Color(0xFF000000)),
];
