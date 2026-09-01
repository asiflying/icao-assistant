import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/sentence_model.dart';
import '../../providers/settings_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/shared/responsive_layout.dart';

/// 设置主页面
///
/// 外观、播放设置直接在页面内展开，关于本应用作为独立入口跳转到二级页。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
      ),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: ListView(
          children: [
            // ===== 外观：主题模式 =====
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '外观',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            RadioGroup<ThemeModePreference>(
              groupValue: themeMode,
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
                    secondary: Icon(_getThemeIcon(mode)),
                  );
                }).toList(),
              ),
            ),
            const Divider(height: 1),

            // ===== 播放：播放模式 =====
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '播放模式',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            RadioGroup<PlayMode>(
              groupValue: settings.playMode,
              onChanged: (value) {
                if (value != null) {
                  ref.read(settingsProvider.notifier).setPlayMode(value);
                }
              },
              child: Column(
                children: PlayMode.values.map((mode) {
                  return RadioListTile<PlayMode>(
                    value: mode,
                    title: Text(mode.label),
                    secondary: Icon(_getPlayModeIcon(mode)),
                  );
                }).toList(),
              ),
            ),
            const Divider(height: 1),

            // ===== 播放：播放倍速 =====
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '播放倍速',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            RadioGroup<double>(
              groupValue: settings.speed,
              onChanged: (value) {
                if (value != null) {
                  ref.read(settingsProvider.notifier).setSpeed(value);
                }
              },
              child: Column(
                children: AppConstants.availableSpeeds.map((speed) {
                  return RadioListTile<double>(
                    value: speed,
                    title: Text('${speed}x'),
                    secondary: const Icon(Icons.speed),
                  );
                }).toList(),
              ),
            ),
            const Divider(height: 1),

            // ===== 关于本应用（入口） =====
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('关于本应用'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/about'),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getThemeIcon(ThemeModePreference mode) {
    switch (mode) {
      case ThemeModePreference.system:
        return Icons.brightness_auto;
      case ThemeModePreference.light:
        return Icons.light_mode;
      case ThemeModePreference.dark:
        return Icons.dark_mode;
    }
  }

  IconData _getPlayModeIcon(PlayMode mode) {
    switch (mode) {
      case PlayMode.autoNext:
        return Icons.playlist_play;
      case PlayMode.loopCurrent:
        return Icons.repeat_one;
      case PlayMode.pauseAfter:
        return Icons.pause_circle_outline;
    }
  }
}
