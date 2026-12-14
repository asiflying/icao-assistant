import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/sentence_model.dart';
import '../../providers/audio_player_provider.dart';
import '../../providers/folders_provider.dart';
import '../../providers/sentence_list_provider.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/sentence_list_tile.dart';

/// 一级界面：播放列表
///
/// 展示711条句子数据，支持排序模式切换，已收藏的句子显示金色五角星标记。
/// 点击列表项跳转到播放详情页；右上角提供「收藏夹」入口。
///
/// 性能优化：使用 select 只监听当前播放句子的 blueBookOrder 与收藏 ID 集合，
/// 避免播放进度每秒更新导致整个列表重建。
///
/// 播放高亮：按 `blueBookOrder` 匹配而非索引匹配 —— 播放源可能是收藏夹，
/// 此时 currentIndex 是「收藏列表内位置」，用它比对全量列表会高亮错误的行。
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

  /// 当前播放项专用 key：供定位按钮读取其真实 context 做精确滚动对齐。
  final GlobalKey _currentTileKey = GlobalKey(debugLabel: 'audio-list-current');

  /// 列表项高度：通过 ListView.itemExtent 固定为真实渲染高度（~82px），
  /// 使「索引 × 高度」的滚动估算与虚拟滚动实际几何一致，消除定位偏移。
  static const double _itemHeight = 82.0;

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

  /// 滚动到当前播放句子所在位置
  ///
  /// 在列表数据已加载、存在当前播放句子时执行滚动。
  /// 由于使用 context.push()/context.pop() 导航，AudioListPage 状态不会丢失，
  /// ScrollController 始终保持连接，因此每次当前句子或列表数据变化时均可滚动。
  ///
  /// 注意：目标位置按 `blueBookOrder` 在当前排序列表中查找，
  /// 而不是直接使用 currentIndex —— 播放源为收藏夹时 currentIndex
  /// 指的是收藏列表内位置，直接使用会滚动到错误的行。
  /// 滚动到当前播放句子所在位置（精确定位，不依赖固定 item 高度估算）。
  ///
  /// 优先用 [Scrollable.ensureVisible] 读取播放项 tile 的真实 context 做对齐；
  /// 若播放项在 ListView 虚拟滚动范围之外（context 为 null），
  /// 先按 itemExtent（已固定为真实高度）粗滚到附近触发构建，下一帧再精确对齐。
  void _scrollToCurrentSentence() {
    final listState = ref.read(sentenceListProvider);
    if (listState.isLoading || listState.errorMessage != null) return;
    if (listState.sortedSentences.isEmpty) return;

    final currentSentence = ref.read(
      audioPlayerProvider.select((s) => s.currentSentence),
    );
    if (currentSentence == null) return;

    final targetIndex = listState.sortedSentences.indexWhere(
      (s) => s.blueBookOrder == currentSentence.blueBookOrder,
    );
    if (targetIndex < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;

      final ctx = _currentTileKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          alignment: 0.5,
        );
        return;
      }

      // 离屏：粗滚到附近（itemExtent 已固定为真实高度，估算即精确），
      // 触发构建后于下一帧精确对齐。
      final estimated = (targetIndex * _itemHeight).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.jumpTo(estimated);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _currentTileKey.currentContext;
        if (c != null) {
          Scrollable.ensureVisible(
            c,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            alignment: 0.5,
          );
        }
      });
    });
  }

  /// 手动“定位当前播放”按钮：滚动到当前播放句子，无当前句子时给出提示。
  /// 与自动滚动区分（自动滚动在 currentSentence 变化时静默执行，不弹提示）。
  void _locateCurrentSentence() {
    final currentSentence = ref.read(
      audioPlayerProvider.select((s) => s.currentSentence),
    );
    if (currentSentence == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前没有正在播放的句子')),
      );
      return;
    }
    _scrollToCurrentSentence();
  }

  @override
  Widget build(BuildContext context) {
    final listState = ref.watch(sentenceListProvider);
    // 只监听当前播放句子的 blueBookOrder，避免播放进度每秒更新导致整个列表重建
    final currentOrder = ref.watch(
      audioPlayerProvider.select((s) => s.currentSentence?.blueBookOrder),
    );
    // 只监听收藏并集（属于任一收藏夹即实心），收藏变化时刷新五角星标记
    final favoritedOrders = ref.watch(favoritedOrdersProvider);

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

    // 监听当前播放句子变化，触发自动滚动
    // ref.listen 在 build 中调用，首次构建也会触发，后续状态变化时再次触发
    ref.listen(
      audioPlayerProvider.select((s) => s.currentSentence?.blueBookOrder),
      (previous, next) {
        if (_isSortModeChanging) return; // 排序模式切换中，跳过滚动
        _scrollToCurrentSentence();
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
          _scrollToCurrentSentence();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('听音频'),
        actions: [
          // 定位当前播放句子：从播放页返回后一键滚动到当前播放项并高亮
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: '定位当前播放',
            onPressed: _locateCurrentSentence,
          ),
          // 收藏夹入口（独立二级页面，底部导航自动隐藏）
          IconButton(
            icon: const Icon(Icons.star_outline),
            tooltip: '收藏夹',
            onPressed: () => context.push('/favorites'),
          ),
        ],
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
              child: _buildBody(context, listState, currentOrder, favoritedOrders),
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
  ///
  /// [currentOrder] 当前播放句子的 blueBookOrder（null 表示尚未播放）
  /// [favoritedOrders] 已收藏句子的 blueBookOrder 并集（属于任一收藏夹）
  Widget _buildBody(
    BuildContext context,
    SentenceListState listState,
    int? currentOrder,
    Set<int> favoritedOrders,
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
      itemExtent: _itemHeight,
      itemCount: listState.sortedSentences.length,
      itemBuilder: (context, index) {
        final sentence = listState.sortedSentences[index];
        return SentenceListTile(
          sentence: sentence,
          index: index,
          isPlaying: currentOrder == sentence.blueBookOrder,
          isFavorite: favoritedOrders.contains(sentence.blueBookOrder),
          locateKey: _currentTileKey,
        );
      },
    );
  }
}
