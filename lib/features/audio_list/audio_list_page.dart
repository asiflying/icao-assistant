import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/sentence_model.dart';
import '../../providers/audio_player_provider.dart';
import '../../providers/sentence_list_provider.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/sentence_list_tile.dart';

/// 一级界面：播放列表
///
/// 展示711条句子数据，支持排序模式切换。
/// 点击列表项跳转到播放详情页。
///
/// 性能优化：使用 select 只监听 currentIndex，避免播放进度更新
/// 导致整个列表重建。
///
/// 自动滚动：列表数据加载完成且恢复上次播放位置后，
/// 自动滚动到当前播放项。
class AudioListPage extends ConsumerStatefulWidget {
  const AudioListPage({super.key});

  @override
  ConsumerState<AudioListPage> createState() => _AudioListPageState();
}

class _AudioListPageState extends ConsumerState<AudioListPage> {
  /// 滚动控制器，用于自动定位到上次播放位置
  final ScrollController _scrollController = ScrollController();

  /// 列表项估算高度（ListTile 两行 + subtitle 标准高度）
  static const double _itemHeight = 72.0;

  /// 小蓝本模式的滚动偏移量
  double _blueBookScrollOffset = 0.0;

  /// 等级模式的滚动偏移量
  double _levelScrollOffset = 0.0;

  /// 是否正在切换排序模式（防止 currentIndex 变化触发滚动）
  bool _isSortModeChanging = false;

  /// 是否已完成首次滚动（仅首次加载数据时滚动到当前播放项）
  bool _hasInitialScrolled = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// 滚动到当前播放索引位置
  ///
  /// 在列表数据已加载、currentIndex 不为 null 时执行滚动。
  /// 由于使用 context.push()/context.pop() 导航，AudioListPage 状态不会丢失，
  /// ScrollController 始终保持连接，因此每次 currentIndex 或列表数据变化时均可滚动。
  void _scrollToCurrentIndex() {
    final listState = ref.read(sentenceListProvider);
    if (listState.isLoading || listState.errorMessage != null) return;
    if (listState.sortedSentences.isEmpty) return;

    final currentIndex = ref.read(
      audioPlayerProvider.select((s) => s.currentIndex),
    );
    if (currentIndex == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        currentIndex * _itemHeight,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final listState = ref.watch(sentenceListProvider);
    // 只监听 currentIndex，避免播放进度每秒更新导致整个列表重建
    final currentIndex =
        ref.watch(audioPlayerProvider.select((s) => s.currentIndex));

    // 监听排序模式变化：保存旧模式滚动位置，恢复新模式滚动位置
    ref.listen(
      sentenceListProvider.select((s) => s.sortMode),
      (previous, next) {
        if (previous == null || previous == next) return;

        // 保存当前滚动偏移量到旧模式
        if (_scrollController.hasClients) {
          if (previous == SortMode.blueBook) {
            _blueBookScrollOffset = _scrollController.offset;
          } else {
            _levelScrollOffset = _scrollController.offset;
          }
        }

        // 在下一帧恢复新模式的滚动位置
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_scrollController.hasClients) return;
          final targetOffset = next == SortMode.blueBook
              ? _blueBookScrollOffset
              : _levelScrollOffset;
          _scrollController.jumpTo(targetOffset);
          _isSortModeChanging = false;
        });
      },
    );

    // 监听 currentIndex 变化，触发自动滚动
    // ref.listen 在 build 中调用，首次构建也会触发，后续状态变化时再次触发
    ref.listen(
      audioPlayerProvider.select((s) => s.currentIndex),
      (previous, next) {
        if (_isSortModeChanging) return; // 排序模式切换中，跳过滚动
        _scrollToCurrentIndex();
      },
    );

    // 监听列表数据加载完成
    ref.listen(
      sentenceListProvider.select(
        (s) => (s.isLoading, s.errorMessage, s.sortedSentences.length),
      ),
      (previous, next) {
        if (_isSortModeChanging) return; // 排序模式切换中，跳过
        // 仅首次数据加载完成时滚动到当前播放项
        if (!_hasInitialScrolled && next.$1 == false && next.$3 > 0) {
          _hasInitialScrolled = true;
          _scrollToCurrentIndex();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('听音频'),
      ),
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免控件铺满超宽屏
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: Column(
          children: [
            // 排序选择器
            _buildSortSelector(context, ref, listState.sortMode),
            // 分割线
            Divider(
                height: 1,
                color: Theme.of(context).colorScheme.outlineVariant),
            // 列表区域
            Expanded(
              child: _buildBody(context, listState, currentIndex),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建排序选择器
  Widget _buildSortSelector(
    BuildContext context,
    WidgetRef ref,
    SortMode currentMode,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SegmentedButton<SortMode>(
        segments: const [
          ButtonSegment(
            value: SortMode.blueBook,
            label: Text('小蓝本顺序'),
            icon: Icon(Icons.menu_book, size: 18),
          ),
          ButtonSegment(
            value: SortMode.level,
            label: Text('按等级排序'),
            icon: Icon(Icons.sort, size: 18),
          ),
        ],
        selected: {currentMode},
        onSelectionChanged: (selection) {
          _isSortModeChanging = true;
          ref.read(sentenceListProvider.notifier).setSortMode(selection.first);
        },
      ),
    );
  }

  /// 构建列表主体
  Widget _buildBody(
    BuildContext context,
    SentenceListState listState,
    int? currentIndex,
  ) {
    // 加载中
    if (listState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    // 加载失败
    if (listState.errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 16),
              Text(listState.errorMessage!),
            ],
          ),
        ),
      );
    }

    // 无数据
    if (listState.sortedSentences.isEmpty) {
      return const Center(
        child: Text('暂无数据'),
      );
    }

    // 句子列表
    return ListView.builder(
      controller: _scrollController,
      itemCount: listState.sortedSentences.length,
      itemBuilder: (context, index) {
        final sentence = listState.sortedSentences[index];
        final isPlaying = currentIndex == index;
        return SentenceListTile(
          sentence: sentence,
          index: index,
          isPlaying: isPlaying,
        );
      },
    );
  }
}
