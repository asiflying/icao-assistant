import 'package:flutter/material.dart';

import '../../../core/utils/date_util.dart';
import '../../../core/utils/format_util.dart';
import '../../../data/models/stats_models.dart';

/// 日历某日详情 BottomSheet
///
/// 展示当日「听力时长 / 进入次数 / 听句数」三项，
/// 无记录时给出「这一天没有练习记录」而不是一堆 0。
class CalendarDaySheet extends StatelessWidget {
  /// 选中的日期
  final DateTime date;

  /// 当日统计（null = 无记录）
  final DailyStats? stats;

  const CalendarDaySheet({super.key, required this.date, this.stats});

  static Future<void> show(
    BuildContext context, {
    required DateTime date,
    DailyStats? stats,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => CalendarDaySheet(date: date, stats: stats),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final data = stats;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${DateUtil.formatDate(date)} 周${DateUtil.weekdayLabel(date)}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              data == null ? '这一天没有练习记录' : '当日学习情况',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _metric(context, '听力时长',
                    FormatUtil.clock(Duration(seconds: data?.listeningSeconds ?? 0))),
                _metric(context, '进入次数', '${data?.launchCount ?? 0} 次'),
                _metric(context, '听句数', '${data?.sentenceCount ?? 0} 句'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
