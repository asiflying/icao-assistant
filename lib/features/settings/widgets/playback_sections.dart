import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../data/models/sentence_model.dart';
import '../../../providers/settings_provider.dart';
import 'appearance_section.dart';

/// 播放模式分组（自 v2 的 settings_page 迁出，逻辑不变）
class PlaybackModeSection extends ConsumerWidget {
  const PlaybackModeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '播放模式'),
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
                secondary: Icon(_playModeIcon(mode)),
              );
            }).toList(),
          ),
        ),
        // 「播放完暂停后延时自动下一句」模式：展示延时秒数调节
        if (settings.playMode == PlayMode.pauseThenNext)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(Icons.timer_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '暂停后 ${settings.pauseThenNextDelay} 秒自动播放下一句',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Slider(
                        value: settings.pauseThenNextDelay.toDouble(),
                        min: 1,
                        max: 30,
                        divisions: 29,
                        label: '${settings.pauseThenNextDelay} 秒',
                        onChanged: (value) {
                          ref
                              .read(settingsProvider.notifier)
                              .setPauseThenNextDelay(value.round());
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  IconData _playModeIcon(PlayMode mode) {
    switch (mode) {
      case PlayMode.autoNext:
        return Icons.playlist_play;
      case PlayMode.loopCurrent:
        return Icons.repeat_one;
      case PlayMode.pauseAfter:
        return Icons.pause_circle_outline;
      case PlayMode.pauseThenNext:
        return Icons.hourglass_bottom;
    }
  }
}

/// 播放倍速分组
class PlaybackSpeedSection extends ConsumerWidget {
  const PlaybackSpeedSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '播放倍速'),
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
      ],
    );
  }
}
