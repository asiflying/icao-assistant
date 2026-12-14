import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/audio_player_provider.dart';

/// 底部播放控制区
///
/// 包含：
/// 1. 播放进度滑块（Slider）—— 显示当前进度，支持拖动跳转
/// 2. 三个按钮 —— 上一句 / 播放暂停 / 下一句
///
/// 进度条位于按钮上方，左侧显示当前时间，右侧显示总时长。
class PlaybackControls extends ConsumerWidget {
  const PlaybackControls({super.key});

  /// 格式化时长为 mm:ss
  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerState = ref.watch(audioPlayerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final position = playerState.position;
    final duration = playerState.duration;
    final hasDuration = duration.inMilliseconds > 0;

    // Slider 的值需要 clamp 到 [0, max]
    final sliderValue = hasDuration
        ? position.inMilliseconds.toDouble().clamp(
            0.0,
            duration.inMilliseconds.toDouble(),
          )
        : 0.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant,
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ===== 进度条区域 =====
          Row(
            children: [
              // 当前时间
              SizedBox(
                width: 48,
                child: Text(
                  _formatDuration(position),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.left,
                ),
              ),
              // 进度滑块
              Expanded(
                child: Slider(
                  value: sliderValue,
                  max: hasDuration ? duration.inMilliseconds.toDouble() : 1.0,
                  onChangeStart: hasDuration
                      ? (_) {
                          ref
                              .read(audioPlayerProvider.notifier)
                              .setDragging(true);
                        }
                      : null,
                  onChanged: hasDuration
                      ? (value) {
                          ref
                              .read(audioPlayerProvider.notifier)
                              .updateSeekPreview(
                                Duration(milliseconds: value.round()),
                              );
                        }
                      : null,
                  onChangeEnd: hasDuration
                      ? (value) {
                          ref
                              .read(audioPlayerProvider.notifier)
                              .commitSeek(
                                Duration(milliseconds: value.round()),
                              );
                        }
                      : null,
                ),
              ),
              // 总时长
              SizedBox(
                width: 48,
                child: Text(
                  _formatDuration(duration),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // ===== 按钮区域 =====
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // 上一句按钮
              IconButton(
                icon: const Icon(Icons.skip_previous),
                iconSize: 36,
                tooltip: '上一句',
                onPressed: () {
                  ref.read(audioPlayerProvider.notifier).playPrevious();
                },
              ),
              // 播放/暂停按钮
              playerState.isLoading
                  ? const SizedBox(
                      width: 64,
                      height: 64,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : FloatingActionButton.large(
                      onPressed: () {
                        ref.read(audioPlayerProvider.notifier).togglePlayPause();
                      },
                      child: Icon(
                        playerState.isPlaying
                            ? Icons.pause
                            : Icons.play_arrow,
                        size: 36,
                      ),
                    ),
              // 下一句按钮
              IconButton(
                icon: const Icon(Icons.skip_next),
                iconSize: 36,
                tooltip: '下一句',
                onPressed: () {
                  ref.read(audioPlayerProvider.notifier).playNext();
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
