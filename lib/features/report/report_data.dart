import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/stats_constants.dart';
import '../../core/utils/date_util.dart';
import '../../core/utils/format_util.dart';
import '../../data/models/sentence_model.dart';
import '../../data/models/stats_models.dart';
import '../../data/models/study_settings.dart';
import '../../providers/clock_provider.dart';
import '../../providers/sentence_list_provider.dart';
import '../../providers/stats_provider.dart';
import '../../providers/study_settings_provider.dart';
import '../../services/stats_aggregator.dart';

/// 报告单屏内容规格
class SlideSpec {
  /// 小标签
  final String eyebrow;

  /// 主结论 / 大数字
  final String headline;

  /// 解释性标题
  final String title;

  /// 补充说明
  final String caption;

  const SlideSpec({
    required this.eyebrow,
    required this.headline,
    required this.title,
    required this.caption,
  });
}

/// 报告数据装配（纯函数派生，进入页面即渲染，无网络请求）
final reportSlidesProvider = Provider<List<SlideSpec>>((ref) {
  final days = ref.watch(statsProvider.select((state) => state.days));
  final settings = ref.watch(studySettingsProvider);
  final now = ref.watch(clockProvider);
  final sentences = ref.watch(sentenceListProvider.select((s) => s.sentences));
  return buildReportSlides(
    days: days,
    settings: settings,
    now: now,
    sentences: sentences,
  );
});

/// 装配 8 屏报告（无数据时退化为一屏兜底）
List<SlideSpec> buildReportSlides({
  required Map<String, DailyStats> days,
  required StudySettings settings,
  required DateTime now,
  required List<Sentence> sentences,
}) {
  final stage = StatsAggregator.stage(days, settings, now);
  final learningDays = StatsAggregator.learningDays(days);
  final recent7 = StatsAggregator.recent7(days, now);

  // 全局兜底（R-06 §8）：完全没有记录时不进 8 屏
  if (stage.activeDays == 0 && learningDays == 0) {
    return const <SlideSpec>[
      SlideSpec(
        eyebrow: '阶段备考学习报告',
        headline: '还没有学习记录',
        title: '去听一句吧',
        caption: '练习之后，这里会长出你的学习轨迹',
      ),
    ];
  }

  final levelOfOrder = <int, int>{
    for (final sentence in sentences) sentence.blueBookOrder: sentence.level,
  };
  final stageLabel =
      settings.hasStage ? '复习阶段 ${settings.stageLabel}' : '全部学习记录';
  final stageCaption = settings.isStageEnded ? ' · 阶段已结束' : '';

  final slides = <SlideSpec>[];

  // 屏 1：封面
  slides.add(
    SlideSpec(
      eyebrow: '阶段备考学习报告',
      headline: learningDays == 0 ? '从今天开始' : '共坚持 $learningDays 天',
      title: stageLabel,
      caption: '生成于 ${DateUtil.formatDate(now)}$stageCaption',
    ),
  );

  // 屏 2：总时长
  final totalMinutes = stage.listening.inMinutes;
  const goalMinutes = StatsConstants.reportDailyGoalMinutes;
  final equivalentDays = totalMinutes ~/ goalMinutes;
  slides.add(
    SlideSpec(
      eyebrow: '总学习时长',
      headline:
          totalMinutes == 0 ? '还没有记录' : FormatUtil.hoursMinutes(stage.listening),
      title: totalMinutes == 0
          ? '听一句就开始计时'
          : '相当于每天 $goalMinutes 分钟练了 $equivalentDays 天',
      caption: '时长按墙钟实测，倍速播放按其真实耗时计入',
    ),
  );

  // 屏 3：总句数
  slides.add(
    SlideSpec(
      eyebrow: '听力句数',
      headline: stage.sentenceCount == 0
          ? '去听一句吧'
          : '共听了 ${stage.sentenceCount} 句',
      title: stage.sentenceCount == 0
          ? '还没有计次记录'
          : '涉及 ${stage.distinctSentences} 句不同内容',
      caption: '同一句重复听会计入总句数',
    ),
  );

  // 屏 4：学习天数
  slides.add(
    SlideSpec(
      eyebrow: '学习天数',
      headline: stage.activeDays == 0
          ? '还没有练习记录'
          : '${stage.activeDays} 天有练习记录',
      // maxStreak 是「全历史」口径（PRD §6.5），与上一行区间 activeDays 不同源，
      // 文案必须标注范围，避免被读成本阶段内的连续天数。
      title: '历史最长连续 ${stage.maxStreak} 天 · 累计进入 ${stage.launchCount} 次',
      caption: '当日听力 ≥ ${StatsConstants.studyDayMinSeconds} 秒才计为学习日',
    ),
  );

  // 屏 5：时段偏好
  final bestHour = StatsAggregator.bestHour(stage.hourSeconds);
  slides.add(
    SlideSpec(
      eyebrow: '时段偏好',
      headline: bestHour == null
          ? '还没形成固定时段'
          : '${_twoDigits(bestHour)}:00–${_twoDigits(bestHour + 1)}:00',
      title: bestHour == null ? '多练几天就能看出规律' : '你最常在这个时段练习',
      caption: '按小时累计听力时长取最大值',
    ),
  );

  // 屏 6：难度偏好
  final levelCounts =
      StatsAggregator.countByLevel(stage.countsByOrder, levelOfOrder);
  final levelTotal = levelCounts.values.fold<int>(0, (sum, value) => sum + value);
  int? topLevel;
  var topLevelCount = 0;
  final levelKeys = levelCounts.keys.toList()..sort();
  for (final level in levelKeys) {
    final count = levelCounts[level] ?? 0;
    if (count > topLevelCount) {
      topLevelCount = count;
      topLevel = level;
    }
  }
  slides.add(
    SlideSpec(
      eyebrow: '难度偏好',
      headline: topLevel == null ? '还没有偏好数据' : 'Level $topLevel',
      title: topLevel == null
          ? '听几句不同等级的句子试试'
          : '$topLevelCount 句 · 占比 ${FormatUtil.percent(topLevelCount, levelTotal)}',
      caption: '按句子等级归并计次',
    ),
  );

  // 屏 7：阶段日均
  final stageDays = stage.activeDays == 0 ? 1 : stage.activeDays;
  final avgMinutes = stage.listening.inMinutes ~/ stageDays;
  final avgSentences = stage.sentenceCount ~/ stageDays;
  final recent7AvgMinutes = recent7.listening.inMinutes ~/ 7;
  final comparison = avgMinutes > recent7AvgMinutes
      ? '比近 7 天高'
      : (avgMinutes < recent7AvgMinutes ? '比近 7 天低' : '与近 7 天持平');
  slides.add(
    SlideSpec(
      eyebrow: '阶段日均',
      headline: '日均 $avgMinutes 分钟',
      title: '日均 $avgSentences 句 · $comparison',
      caption: '按有记录的天数平均（$stageDays 天）',
    ),
  );

  // 屏 8：结尾
  slides.add(
    const SlideSpec(
      eyebrow: '继续加油',
      headline: '继续加油',
      title: '坚持就是最短的路',
      caption: '数据只保存在本机，随时可以在设置中清除',
    ),
  );

  return slides;
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
