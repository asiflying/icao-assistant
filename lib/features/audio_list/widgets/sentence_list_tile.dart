import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/format_util.dart';
import '../../../data/models/sentence_model.dart';
import '../../../providers/folders_provider.dart';
import '../../../providers/stats_provider.dart';

/// 句子列表项组件
///
/// 使用 ListTile 展示英文原文（最多2行）、等级标签、收藏标记与收听次数。
/// 点击后跳转到播放详情页；从收藏夹进入时通过 `source=folder&folder=<id>`
/// 告知详情页按「哪个夹的列表」播放，保证索引口径一致。
class SentenceListTile extends ConsumerWidget {
  /// 句子数据
  final Sentence sentence;

  /// 在所属列表中的索引（全量排序列表 或 某个收藏夹列表）
  final int index;

  /// 是否为当前播放项
  final bool isPlaying;

  /// 是否已收藏（属于任一收藏夹即为 true，显示金色五角星）
  final bool isFavorite;

  /// 本列表项所属的播放列表来源，决定跳转详情页时的播放列表口径
  final PlaylistSource source;

  /// 收藏夹 ID（仅 [source] == [PlaylistSource.folder] 时使用）
  final String? folderId;

  /// 定位按钮使用的 key：仅「当前播放项」会被赋予该 key，
  /// 供 [Scrollable.ensureVisible] 读取其真实 context 做精确滚动对齐，
  /// 从而彻底摆脱「固定 item 高度」估算带来的线性偏移。
  /// 该 key 由页面以实例级传入，避免列表页与收藏页同时挂载时产生重复 key。
  final GlobalKey? locateKey;

  const SentenceListTile({
    super.key,
    required this.sentence,
    required this.index,
    this.isPlaying = false,
    this.isFavorite = false,
    this.source = PlaylistSource.all,
    this.folderId,
    this.locateKey,
  });

  /// 构建详情页路由地址
  ///
  /// 收藏夹来源必须带 `folder` 参数：只带 `source=folder` 时详情页会回落默认夹，
  /// 索引就会指向默认夹里的另一个句子（架构文档 §10 易错点 2）。
  String get _detailRoute {
    if (source == PlaylistSource.folder) {
      final id = folderId ?? FoldersState.defaultFolderId;
      return '/detail/$index?source=folder&folder=$id';
    }
    return '/detail/$index';
  }

  /// 获取等级对应的颜色
  Color _getLevelColor(int level, ColorScheme colorScheme) {
    switch (level) {
      case 2:
        return Colors.blue;
      case 3:
        return Colors.orange;
      case 4:
        return Colors.red;
      default:
        return colorScheme.outline;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final levelColor = _getLevelColor(sentence.level, colorScheme);
    // 逐句监听收听次数：某句计次变化不会重建整个列表
    final playCount = ref.watch(sentencePlayCountProvider(sentence.blueBookOrder));

    return ListTile(
      key: isPlaying ? locateKey : null,
      leading: CircleAvatar(
        backgroundColor: isPlaying
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest,
        child: Text(
          '${index + 1}',
          style: TextStyle(
            color: isPlaying
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      title: Text(
        sentence.englishText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isPlaying ? colorScheme.primary : null,
          fontWeight: isPlaying ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: levelColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                sentence.levelLabel,
                style: TextStyle(
                  color: levelColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              FormatUtil.playCount(playCount),
              style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
            ),
            // 已收藏标记：金色五角星，未收藏时不占位
            if (isFavorite) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.star,
                size: 14,
                color: Colors.amber,
              ),
            ],
            const SizedBox(width: 6),
            if (isPlaying)
              Icon(
                Icons.volume_up,
                size: 14,
                color: colorScheme.primary,
              ),
          ],
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        context.push(_detailRoute);
      },
    );
  }
}
