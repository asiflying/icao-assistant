import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/format_util.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/study_settings_provider.dart';

/// 首页学习统计概览（8 项，2 列 × 4 行）
///
/// 加载中统一显示 `—`：统计读盘是异步的，直接显示 0 会先闪一下 0 →
/// 真值，观感上像「数据丢了」（PRD §8）。
class StatsOverviewCard extends ConsumerWidget {
  const StatsOverviewCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoaded = ref.watch(statsProvider.select((state) => state.isLoaded));
    final today = ref.watch(todayStatsProvider);
    final week = ref.watch(recent7StatsProvider);
    final stage = ref.watch(stageStatsProvider);
    final learning = ref.watch(learningDaysProvider);
    final hasStage = ref.watch(studySettingsProvider.select((s) => s.hasStage));

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    String value(String text) => isLoaded ? text : '—';

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.insights, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '学习统计',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.push('/stats'),
                  child: const Text('查看详情'),
                ),
              ],
            ),
            _buildMetricRow(context, [
              _Metric('今日听力', value(FormatUtil.minutes(today.listening))),
              _Metric('今日进入', value(FormatUtil.times(today.launchCount))),
            ]),
            _buildMetricRow(context, [
              _Metric('今日听句', value(FormatUtil.sentences(today.sentenceCount))),
              _Metric('近7天时长', value(FormatUtil.minutes(week.listening))),
            ]),
            _buildMetricRow(context, [
              _Metric('近7天进入', value(FormatUtil.days(week.activeDays))),
              _Metric('近7天听句', value(FormatUtil.sentences(week.sentenceCount))),
            ]),
            _buildMetricRow(context, [
              _Metric(
                '本阶段时长',
                hasStage ? value(FormatUtil.minutes(stage.listening)) : '—',
              ),
              _Metric('学习天数', value(FormatUtil.days(learning.total))),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricRow(BuildContext context, List<_Metric> metrics) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          for (final metric in metrics)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    metric.value,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    metric.label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 单个指标（值 + 标签）
class _Metric {
  final String label;
  final String value;

  const _Metric(this.label, this.value);
}
