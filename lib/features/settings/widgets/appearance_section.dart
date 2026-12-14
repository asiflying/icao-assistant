import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/sentence_model.dart';
import '../../../data/models/theme_settings.dart';
import '../../../providers/theme_provider.dart';
import 'seed_color_picker_sheet.dart';

/// 设置分组标题（各 section 共用，保证分组视觉一致）
class SettingsGroupHeader extends StatelessWidget {
  /// 分组名称
  final String title;

  const SettingsGroupHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 外观分组：主题模式（系统/浅/深）+ 主题色（跟随系统取色 / 7 预设 / 自定义）
///
/// 主题色与亮暗模式正交：亮暗决定明度，种子色决定色相，可自由组合。
/// v3.0.1 修订：三个主题色选项**不再带解释小字**（用户要求精简），
/// 且「自定义」点击必定打开取色面板（见 [_buildCustomRow] 的说明）。
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '外观'),
        RadioGroup<ThemeModePreference>(
          groupValue: settings.mode,
          onChanged: (value) {
            if (value != null) {
              ref.read(themeProvider.notifier).setMode(value);
            }
          },
          child: Column(
            children: ThemeModePreference.values.map((mode) {
              return RadioListTile<ThemeModePreference>(
                value: mode,
                title: Text(mode.label),
                secondary: Icon(_themeModeIcon(mode)),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            '主题色',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        RadioGroup<SeedMode>(
          groupValue: settings.seedMode,
          onChanged: (value) {
            if (value == null) return;
            switch (value) {
              case SeedMode.system:
                ref.read(themeProvider.notifier).useSystemSeed();
              case SeedMode.preset:
                ref.read(themeProvider.notifier).setSeed(
                      SeedMode.preset,
                      settings.seedColor ?? presetSeeds.first.color,
                    );
              case SeedMode.custom:
                // 正常情况下「自定义」行被 IgnorePointer 包裹、由外层 InkWell
                // 拦截点击，走不到这里；保留分支是为了无障碍点击等仍能打开面板。
                _openCustomPicker(context, ref, settings);
            }
          },
          child: Column(
            children: [
              const RadioListTile<SeedMode>(
                value: SeedMode.system,
                title: Text('跟随系统取色'),
                secondary: Icon(Icons.brightness_auto),
              ),
              const RadioListTile<SeedMode>(
                value: SeedMode.preset,
                title: Text('预设色板'),
                secondary: Icon(Icons.palette_outlined),
              ),
              _buildPresetRow(context, ref, settings),
              _buildCustomRow(context, ref, settings),
            ],
          ),
        ),
      ],
    );
  }

  /// 「自定义」行
  ///
  /// 为什么不用普通的 `RadioListTile`：`RadioGroup.onChanged` 只在
  /// `groupValue` **发生变化**时回调 —— 用户当前已是 `custom` 时再点一次
  /// 「自定义」不会触发回调，取色面板打不开（真实 Bug）。
  /// 因此这里用外层 `InkWell` 无条件打开面板，内层 Radio 只负责显示选中态
  /// （用 `IgnorePointer` 屏蔽它自己的点击，避免同一次手势双重处理）。
  Widget _buildCustomRow(
    BuildContext context,
    WidgetRef ref,
    ThemeSettings settings,
  ) {
    return InkWell(
      onTap: () => _openCustomPicker(context, ref, settings),
      child: const IgnorePointer(
        child: RadioListTile<SeedMode>(
          value: SeedMode.custom,
          title: Text('自定义'),
          secondary: Icon(Icons.colorize),
        ),
      ),
    );
  }

  /// 7 个预设色圆点（选中项带勾）
  Widget _buildPresetRow(
    BuildContext context,
    WidgetRef ref,
    ThemeSettings settings,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final isPreset = settings.seedMode == SeedMode.preset;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final preset in presetSeeds)
            Tooltip(
              message: preset.name,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => ref
                    .read(themeProvider.notifier)
                    .setSeed(SeedMode.preset, preset.color),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: preset.color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isPreset && settings.seedColor == preset.color
                          ? colorScheme.onSurface
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: isPreset && settings.seedColor == preset.color
                      // 勾选图标叠在任意色相上，无法从 colorScheme 取到可用对比色，
                      // 只能按色块自身明度选黑/白，保证浅黄与深蓝都看得清。
                      ? Icon(
                          Icons.check,
                          size: 20,
                          color: ThemeData.estimateBrightnessForColor(
                                    preset.color,
                                  ) ==
                                  Brightness.dark
                              ? Colors.white
                              : Colors.black87,
                        )
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 打开自定义取色面板（实时预览，取消则还原来源与颜色）
  Future<void> _openCustomPicker(
    BuildContext context,
    WidgetRef ref,
    ThemeSettings settings,
  ) async {
    await SeedColorPickerSheet.show(
      context,
      initialColor: settings.seedColor ?? presetSeeds.first.color,
      // 传入当前来源，保证「取消」能连模式一起还原（预设 → 仍是预设）
      initialMode: settings.seedMode,
    );
  }

  IconData _themeModeIcon(ThemeModePreference mode) {
    switch (mode) {
      case ThemeModePreference.system:
        return Icons.brightness_auto;
      case ThemeModePreference.light:
        return Icons.light_mode;
      case ThemeModePreference.dark:
        return Icons.dark_mode;
    }
  }
}
