import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/exam_countdown_card.dart';
import 'widgets/quote_card.dart';
import 'widgets/report_entry_card.dart';
import 'widgets/stats_overview_card.dart';
import 'widgets/study_calendar_card.dart';

/// 一级界面：首页（原「一言」页升级）
///
/// 区块顺序（PRD §5.1）：一言紧凑卡 → 考试倒计时 → 备考日历 → 学习统计 → 报告入口。
/// - 窄屏单列滚动；宽屏（≥600）日历与统计并排，整页套 [MaxWidthContent]
/// - 整个页面只有**一个**滚动视图，日历/统计内部不再嵌套滚动
///
/// 路由路径保持 `/quote` 不变（保住深链），Tab1 文案为「首页」。
class HomeDashboardPage extends ConsumerWidget {
  const HomeDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConstants.appName),
        actions: [
          IconButton(
            icon: const Icon(Icons.insights),
            tooltip: '学习统计',
            onPressed: () => context.push('/stats'),
          ),
        ],
      ),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 600;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                const QuoteCard(),
                const SizedBox(height: 12),
                const ExamCountdownCard(),
                const SizedBox(height: 12),
                if (isWide)
                  // 宽屏并排：日历较窄、统计较宽，避免数字被挤断行
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 4, child: StudyCalendarCard()),
                      SizedBox(width: 12),
                      Expanded(flex: 5, child: StatsOverviewCard()),
                    ],
                  )
                else ...[
                  const StudyCalendarCard(),
                  const SizedBox(height: 12),
                  const StatsOverviewCard(),
                ],
                const SizedBox(height: 12),
                const ReportEntryCard(),
              ],
            );
          },
        ),
      ),
    );
  }
}
