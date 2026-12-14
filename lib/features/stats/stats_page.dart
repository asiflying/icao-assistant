import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/stats_provider.dart';
import '../../providers/study_settings_provider.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/stats_metric_grid.dart';
import 'widgets/top_sentences_section.dart';
import 'widgets/week_bar_chart.dart';

/// 统计区间
enum StatsSegment {
  /// 今日
  today,

  /// 近 7 天（含今日的滚动窗口）
  week,

  /// 本复习阶段
  stage;

  String get label {
    switch (this) {
      case StatsSegment.today:
        return '今日';
      case StatsSegment.week:
        return '近 7 天';
      case StatsSegment.stage:
        return '本复习阶段';
    }
  }
}

/// 二级界面：学习统计详情
///
/// 三段切换（今日 / 近 7 天 / 本复习阶段）+ 指标网格 + 近 7 天柱状图 + Top 5。
/// 未设置复习阶段时第三段置灰不可选，并给出 Tooltip 引导（PRD §8）。
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  StatsSegment _segment = StatsSegment.today;

  @override
  Widget build(BuildContext context) {
    final hasStage = ref.watch(studySettingsProvider.select((s) => s.hasStage));
    final isLoaded = ref.watch(statsProvider.select((state) => state.isLoaded));
    // 阶段被清空后避免停留在不可用区间
    final effectiveSegment =
        (!hasStage && _segment == StatsSegment.stage) ? StatsSegment.today : _segment;
    final range = switch (effectiveSegment) {
      StatsSegment.today => ref.watch(todayStatsProvider),
      StatsSegment.week => ref.watch(recent7StatsProvider),
      StatsSegment.stage => ref.watch(stageStatsProvider),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('学习统计')),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Tooltip(
                message: hasStage ? '切换统计区间' : '先在设置中设置复习阶段',
                child: SegmentedButton<StatsSegment>(
                  segments: [
                    const ButtonSegment(
                      value: StatsSegment.today,
                      label: Text('今日'),
                    ),
                    const ButtonSegment(
                      value: StatsSegment.week,
                      label: Text('近 7 天'),
                    ),
                    ButtonSegment(
                      value: StatsSegment.stage,
                      label: const Text('本复习阶段'),
                      enabled: hasStage,
                    ),
                  ],
                  selected: {effectiveSegment},
                  onSelectionChanged: (selection) {
                    setState(() => _segment = selection.first);
                  },
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  StatsMetricGrid(
                    title: effectiveSegment.label,
                    stats: range,
                    isLoaded: isLoaded,
                  ),
                  const SizedBox(height: 12),
                  const WeekBarChart(),
                  const SizedBox(height: 12),
                  TopSentencesSection(
                    countsByOrder: range.countsByOrder,
                    isLoaded: isLoaded,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () => context.push('/report'),
                    icon: const Icon(Icons.auto_graph),
                    label: const Text('生成阶段备考学习报告'),
                  ),
                  if (!hasStage) ...[
                    const SizedBox(height: 8),
                    Text(
                      '未设置复习阶段时，报告按「全部学习记录」统计',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
