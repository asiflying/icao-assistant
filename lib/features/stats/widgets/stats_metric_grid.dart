import 'package:flutter/material.dart';

import '../../../core/utils/format_util.dart';
import '../../../data/models/stats_models.dart';

/// 统计指标网格（首页与统计页共用同一套口径）
///
/// [isLoaded] 为 false 时全部显示 `—`，避免「先闪 0 再变真值」。
class StatsMetricGrid extends StatelessWidget {
  /// 区间标题（今日 / 近 7 天 / 本复习阶段）
  final String title;

  /// 区间聚合结果
  final RangeStats stats;

  /// 统计是否已读盘完成
  final bool isLoaded;

  const StatsMetricGrid({
    super.key,
    required this.title,
    required this.stats,
    required this.isLoaded,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    String value(String text) => isLoaded ? text : '—';

    final metrics = <_Metric>[
      _Metric('听力时长', value(FormatUtil.clock(stats.listening))),
      _Metric('进入次数', value(FormatUtil.times(stats.launchCount))),
      _Metric('听句数', value(FormatUtil.sentences(stats.sentenceCount))),
      _Metric('不同句子', value(FormatUtil.sentences(stats.distinctSentences))),
      _Metric('学习天数', value(FormatUtil.days(stats.studyDays))),
      // 口径是「全历史」最长连续（PRD §6.5），与左侧同屏的区间「学习天数」
      // 不同源，标题必须写明范围，否则用户会误读成区间内连续天数。
      _Metric('最长连续（全历史）', value(FormatUtil.days(stats.maxStreak))),
    ];

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            for (var row = 0; row < metrics.length; row += 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: _buildMetric(context, metrics[row])),
                    Expanded(
                      child: row + 1 < metrics.length
                          ? _buildMetric(context, metrics[row + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetric(BuildContext context, _Metric metric) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          metric.value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          metric.label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// 单个指标
class _Metric {
  final String label;
  final String value;

  const _Metric(this.label, this.value);
}
