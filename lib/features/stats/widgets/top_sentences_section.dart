import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/stats_constants.dart';
import '../../../core/utils/format_util.dart';
import '../../../data/models/sentence_model.dart';
import '../../../providers/sentence_list_provider.dart';
import '../../../services/stats_aggregator.dart';

/// 「听得最多的句子 Top 5」
///
/// 排序：次数降序、同次数按句子编号升序（R-13④）。
/// 点击某句直接跳到播放详情（按全量列表索引，保证 index 口径正确）。
class TopSentencesSection extends ConsumerWidget {
  /// 区间内按句计次
  final Map<int, int> countsByOrder;

  /// 统计是否已读盘完成
  final bool isLoaded;

  const TopSentencesSection({
    super.key,
    required this.countsByOrder,
    required this.isLoaded,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final entries = StatsAggregator.topN(
      countsByOrder,
      StatsConstants.topSentenceLimit,
    );
    final sortedSentences =
        ref.watch(sentenceListProvider.select((state) => state.sortedSentences));

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '听得最多的句子 Top ${StatsConstants.topSentenceLimit}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            if (!isLoaded)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '—',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '还没有收听记录，去听一句吧',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var index = 0; index < entries.length; index++)
                _buildRow(
                  context,
                  sortedSentences,
                  index,
                  entries[index],
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    List<Sentence> sortedSentences,
    int rank,
    MapEntry<int, int> entry,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // 在全量排序列表中定位句子（用于跳转播放页）
    final index = sortedSentences.indexWhere(
      (sentence) => sentence.blueBookOrder == entry.key,
    );
    final sentence = index >= 0 ? sortedSentences[index] : null;
    final text = sentence?.englishText ?? '第 ${entry.key} 句';

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: colorScheme.primaryContainer,
        child: Text(
          '${rank + 1}',
          style: TextStyle(
            fontSize: 12,
            color: colorScheme.onPrimaryContainer,
          ),
        ),
      ),
      title: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        FormatUtil.playCount(entry.value),
        style: theme.textTheme.labelSmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Icon(Icons.play_circle_outline, color: colorScheme.primary),
      onTap: index < 0 ? null : () => context.push('/detail/$index'),
    );
  }
}
