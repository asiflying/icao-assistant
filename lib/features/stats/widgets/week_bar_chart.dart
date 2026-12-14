import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_util.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/stats_provider.dart';

/// 近 7 天听力时长竖条图
///
/// 最高的条为满高基准（R-13③）；全为 0 时所有条退化为 2px 基线，
/// 仍然能看到「有数据/无数据」的区别而不出现除零。
class WeekBarChart extends ConsumerWidget {
  const WeekBarChart({super.key});

  /// 柱体最大高度
  static const double _maxBarHeight = 88;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final today = ref.watch(clockProvider);
    final days = ref.watch(statsProvider.select((state) => state.days));

    // 今日 + 前 6 个自然日（含今日的滚动窗口）
    final entries = List.generate(7, (index) {
      final date = DateUtil.addDays(today, index - 6);
      final stats = days[DateUtil.formatDate(date)];
      return (date: date, seconds: stats?.listeningSeconds ?? 0);
    });
    final maxSeconds = entries.fold<int>(
      0,
      (previous, entry) => math.max(previous, entry.seconds),
    );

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
              '近 7 天听力时长',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final entry in entries)
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${entry.seconds ~/ 60}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: _barHeight(entry.seconds, maxSeconds),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(
                              alpha: entry.seconds > 0 ? 0.72 : 0.18,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateUtil.weekdayLabel(entry.date),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '单位：分钟',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 条高：最高条满高；无数据时保留 2px 基线
  double _barHeight(int seconds, int maxSeconds) {
    if (maxSeconds <= 0 || seconds <= 0) return 2;
    final ratio = seconds / maxSeconds;
    return math.max(2, ratio * _maxBarHeight);
  }
}
