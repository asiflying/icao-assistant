import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/sentence_model.dart';
import '../../providers/audio_player_provider.dart';
import '../../providers/folders_provider.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/favorite_folder_sheet.dart';
import 'widgets/playback_controls.dart';
import 'widgets/text_display_panel.dart';

/// 二级界面：播放详情
///
/// 布局：
/// - 上方：英文文本面板（含"原文"开关）
/// - 中部：中文文本面板（含"释义"开关）
/// - 底部：播放控制区（固定高度，含进度条）
///
/// AppBar 右上角星标 = 收藏夹选择器（一句可归入多个收藏夹，实心 = 属于任一夹）。
///
/// 进入页面时自动调用 playIndex(index, source: source, folderId: folderId)
/// 开始播放；[folderId] 必须与 [source] 一起传递，否则索引口径会漂移。
/// 返回时（无论是系统返回键还是软件内返回按钮）均会停止音频播放，
/// 由 PopScope 统一处理，确保两种返回路径行为一致。
class AudioDetailPage extends ConsumerStatefulWidget {
  /// 进入时要播放的句子索引（在 [source] 指定的列表中的位置）
  final int index;

  /// 播放列表来源
  ///
  /// 从「听音频」一级界面进入为 [PlaylistSource.all]，
  /// 从收藏夹详情进入为 [PlaylistSource.folder]，
  /// 决定上一句 / 下一句在哪个列表内计算。
  final PlaylistSource source;

  /// 收藏夹 ID（仅 [source] == [PlaylistSource.folder] 时有意义）
  final String? folderId;

  const AudioDetailPage({
    super.key,
    required this.index,
    this.source = PlaylistSource.all,
    this.folderId,
  });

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
    // 进入页面时自动播放指定索引的句子（同时切换播放源与所属收藏夹）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(audioPlayerProvider.notifier).playIndex(
            widget.index,
            source: widget.source,
            folderId: widget.folderId,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(audioPlayerProvider);
    final sentence = playerState.currentSentence;
    final englishText = sentence?.englishText ?? '';
    final chineseText = sentence?.chineseText ?? '';
    // 只监听收藏并集，星标实时刷新（一句属于任一夹即实心）
    final favoritedOrders = ref.watch(favoritedOrdersProvider);
    final isFavorite =
        sentence != null && favoritedOrders.contains(sentence.blueBookOrder);

    // 使用 PopScope 统一处理系统返回键、软件内返回按钮两种路径
    // 无论通过哪种方式离开详情页，都确保停止音频播放
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          // 用户已确认离开页面，停止音频播放并重置到开头
          ref.read(audioPlayerProvider.notifier).stop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          // 标题只保留「第 N 句」：收听次数只在「听音频」列表里展示，
          // 详情页重复展示会让标题行冗长（R-v3.0.1-1）。
          title: Text(
            sentence != null
                ? '第 ${playerState.currentIndex != null ? playerState.currentIndex! + 1 : widget.index + 1} 句'
                : '播放详情',
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            // 仅触发 pop，stop() 由 PopScope 统一处理（与系统返回键行为一致）
            onPressed: () => context.pop(),
          ),
          actions: [
            // 收藏夹选择器（当前句子为 null 时不显示，避免无意义操作）
            if (sentence != null)
              IconButton(
                icon: Icon(
                  isFavorite ? Icons.star : Icons.star_border,
                  color: isFavorite ? Theme.of(context).colorScheme.primary : null,
                ),
                tooltip: isFavorite ? '编辑收藏夹' : '加入收藏夹',
                onPressed: () => FavoriteFolderSheet.show(context, sentence),
              ),
          ],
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
