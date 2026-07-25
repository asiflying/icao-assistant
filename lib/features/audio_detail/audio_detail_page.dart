import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/audio_player_provider.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/playback_controls.dart';
import 'widgets/text_display_panel.dart';

/// 二级界面：播放详情
///
/// 布局：
/// - 上方：英文文本面板（含"原文"开关）
/// - 中部：中文文本面板（含"释义"开关）
/// - 底部：播放控制区（固定高度，含进度条）
///
/// 进入页面时自动调用 playIndex(index) 开始播放。
/// 返回时使用 context.pop() 弹出详情页，保留列表页状态，同时停止音频播放。
class AudioDetailPage extends ConsumerStatefulWidget {
  /// 进入时要播放的句子索引（在排序列表中的位置）
  final int index;

  const AudioDetailPage({super.key, required this.index});

  @override
  ConsumerState<AudioDetailPage> createState() => _AudioDetailPageState();
}

class _AudioDetailPageState extends ConsumerState<AudioDetailPage> {
  /// 是否显示英文原文
  bool _showEnglish = true;

  /// 是否显示中文释义
  bool _showChinese = true;

  @override
  void initState() {
    super.initState();
    // 进入页面时自动播放指定索引的句子
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(audioPlayerProvider.notifier).playIndex(widget.index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(audioPlayerProvider);
    final sentence = playerState.currentSentence;
    final englishText = sentence?.englishText ?? '';
    final chineseText = sentence?.chineseText ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          sentence != null
              ? '第 ${playerState.currentIndex != null ? playerState.currentIndex! + 1 : widget.index + 1} 句'
              : '播放详情',
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          // 使用 context.pop() 弹出详情页，保留列表页状态
          onPressed: () {
            // 停止音频播放并重置到开头
            ref.read(audioPlayerProvider.notifier).stop();
            context.pop();
          },
        ),
      ),
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免文本面板铺满超宽屏
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: Column(
          children: [
            // 英文原文区域（含开关）
            Expanded(
              flex: 1,
              child: Column(
                children: [
                  _buildSwitchRow(
                    title: '原文',
                    value: _showEnglish,
                    onChanged: (value) {
                      setState(() => _showEnglish = value);
                    },
                  ),
                  Expanded(
                    child: _showEnglish
                        ? EnglishTextPanel(
                            text: englishText,
                            isLoading:
                                playerState.isLoading && sentence == null,
                          )
                        : _buildHiddenPanel(),
                  ),
                ],
              ),
            ),
            // 中文释义区域（含开关）
            Expanded(
              flex: 1,
              child: Column(
                children: [
                  _buildSwitchRow(
                    title: '释义',
                    value: _showChinese,
                    onChanged: (value) {
                      setState(() => _showChinese = value);
                    },
                  ),
                  Expanded(
                    child: _showChinese
                        ? ChineseTextPanel(text: chineseText)
                        : _buildHiddenPanel(),
                  ),
                ],
              ),
            ),
            // 底部播放控制区（含进度条）
            const PlaybackControls(),
            // 底部安全区域间距
            SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );
  }

  /// 构建标题 + 开关行
  Widget _buildSwitchRow({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  /// 构建隐藏状态下的占位面板
  Widget _buildHiddenPanel() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline,
                size: 32,
                color: colorScheme.outline,
              ),
              const SizedBox(height: 8),
              Text(
                '已隐藏',
                style: TextStyle(color: colorScheme.outline),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
