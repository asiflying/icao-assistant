import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/stats_constants.dart';
import '../../../core/utils/date_util.dart';
import '../../../data/models/stats_models.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/stats_provider.dart';
import 'calendar_day_sheet.dart';

/// 备考日历卡片（月视图 + 4 档热力）
///
/// - 每日按当日听力时长分 4 档着色（0 无填充 / ≤10 分钟 / ≤30 分钟 / >30 分钟）
/// - 今日描边、未来日置灰不可点、点选某日弹出当日详情
/// - 颜色只用 `colorScheme.primary` 的不同 alpha 派生，不硬编码颜色，
///   保证任意种子色与亮暗主题下都可辨
class StudyCalendarCard extends ConsumerStatefulWidget {
  const StudyCalendarCard({super.key});

  @override
  ConsumerState<StudyCalendarCard> createState() => _StudyCalendarCardState();
}

class _StudyCalendarCardState extends ConsumerState<StudyCalendarCard> {
  /// 当前展示的月份（固定为当月 1 日）
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    final now = DateUtil.today;
    _visibleMonth = DateTime(now.year, now.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(clockProvider);
    final days = ref.watch(statsProvider.select((state) => state.days));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cells = DateUtil.monthGrid(_visibleMonth);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context),
            // 星期表头
            Row(
              children: [
                for (final label in DateUtil.calendarHeaders)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // 日期网格（按周分行，周日起始与表头对齐）
            for (var row = 0; row < cells.length ~/ 7; row++)
              Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _buildDayCell(
                        context,
                        cells[row * 7 + column],
                        days,
                        today,
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            _buildLegend(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          iconSize: 20,
          tooltip: '上个月',
          onPressed: () => setState(
            () => _visibleMonth = DateUtil.addMonths(_visibleMonth, -1),
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              DateUtil.monthTitle(_visibleMonth),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: () {
            final now = DateUtil.today;
            setState(() => _visibleMonth = DateTime(now.year, now.month, 1));
          },
          child: const Text('今天'),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          iconSize: 20,
          tooltip: '下个月',
          onPressed: () => setState(
            () => _visibleMonth = DateUtil.addMonths(_visibleMonth, 1),
          ),
        ),
      ],
    );
  }

  /// 单个日期格
  Widget _buildDayCell(
    BuildContext context,
    DateTime? date,
    Map<String, DailyStats> days,
    DateTime today,
  ) {
    if (date == null) return const SizedBox(height: 34);

    final colorScheme = Theme.of(context).colorScheme;
    final isToday = DateUtil.isSameDay(date, today);
    final isFuture = DateUtil.isFutureDay(date, today);
    final stats = days[DateUtil.formatDate(date)];
    final level = _heatLevel(stats?.listeningSeconds ?? 0);
    final fill = _fillColor(level, colorScheme);

    // 未来日不可点（还没发生的日子不可能有记录）
    return GestureDetector(
      onTap: isFuture
          ? null
          : () => CalendarDaySheet.show(context, date: date, stats: stats),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(8),
            border: isToday
                ? Border.all(color: colorScheme.primary, width: 1.5)
                : null,
          ),
          child: Text(
            '${date.day}',
            style: TextStyle(
              fontSize: 12,
              color: isFuture
                  ? colorScheme.onSurface.withValues(alpha: 0.38)
                  : (level == 3 ? colorScheme.onPrimary : colorScheme.onSurface),
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  /// 热力档位：0（无记录）/ 1（≤10 分钟）/ 2（≤30 分钟）/ 3（>30 分钟）
  int _heatLevel(int seconds) {
    if (seconds <= 0) return 0;
    final minutes = seconds ~/ 60;
    if (minutes <= StatsConstants.calendarLevel1MaxMinutes) return 1;
    if (minutes <= StatsConstants.calendarLevel2MaxMinutes) return 2;
    return 3;
  }

  Color? _fillColor(int level, ColorScheme colorScheme) {
    switch (level) {
      case 1:
        return colorScheme.primary
            .withValues(alpha: StatsConstants.calendarLevel1Alpha);
      case 2:
        return colorScheme.primary
            .withValues(alpha: StatsConstants.calendarLevel2Alpha);
      case 3:
        return colorScheme.primary
            .withValues(alpha: StatsConstants.calendarLevel3Alpha);
      default:
        return null;
    }
  }

  /// 图例：无 / <10 分 / 10–30 分 / >30 分
  Widget _buildLegend(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    const labels = ['无', '<10分', '10-30分', '>30分'];

    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (var level = 0; level < labels.length; level++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _fillColor(level, colorScheme),
                  borderRadius: BorderRadius.circular(3),
                  border: level == 0
                      ? Border.all(color: colorScheme.outlineVariant)
                      : null,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                labels[level],
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
