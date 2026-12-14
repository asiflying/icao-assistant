import '../core/constants/stats_constants.dart';
import '../core/utils/date_util.dart';
import '../data/models/stats_models.dart';
import '../data/models/study_settings.dart';

/// 统计聚合（全静态纯函数）
///
/// 全部输入为「不可变快照 → 不可变结果」，不持有状态、不写盘，
/// 便于单独验证口径（今日 / 近 7 天 / 本复习阶段 / 学习天数 / Top N）。
class StatsAggregator {
  StatsAggregator._();

  /// 区间聚合（含首含尾，按本地自然日）
  static RangeStats range(
    Map<String, DailyStats> days,
    DateTime from,
    DateTime to,
  ) {
    final start = DateUtil.dateOnly(from);
    final end = DateUtil.dateOnly(to);
    // dayDiff(a, b) = a - b，因此「起始晚于结束」才是非法区间
    if (DateUtil.dayDiff(start, end) > 0) return const RangeStats();

    var listeningSeconds = 0;
    var launchCount = 0;
    var sentenceCount = 0;
    var activeDays = 0;
    var studyDays = 0;
    final hourSeconds = <int, int>{};
    final countsByOrder = <int, int>{};

    for (var cursor = start;
        DateUtil.dayDiff(cursor, end) <= 0;
        cursor = DateUtil.addDays(cursor, 1)) {
      final daily = days[DateUtil.formatDate(cursor)];
      if (daily == null) continue;

      listeningSeconds += daily.listeningSeconds;
      launchCount += daily.launchCount;
      sentenceCount += daily.sentenceCount;
      if (daily.listeningSeconds > 0 || daily.launchCount > 0) activeDays++;
      if (daily.listeningSeconds >= StatsConstants.studyDayMinSeconds) {
        studyDays++;
      }
      daily.hourlySeconds.forEach((hour, seconds) {
        hourSeconds[hour] = (hourSeconds[hour] ?? 0) + seconds;
      });
      daily.sentenceCounts.forEach((order, count) {
        countsByOrder[order] = (countsByOrder[order] ?? 0) + count;
      });
    }

    return RangeStats(
      listening: Duration(seconds: listeningSeconds),
      launchCount: launchCount,
      sentenceCount: sentenceCount,
      distinctSentences: countsByOrder.length,
      activeDays: activeDays,
      studyDays: studyDays,
      maxStreak: maxStreak(days),
      hourSeconds: hourSeconds,
      countsByOrder: countsByOrder,
      topSentences: topN(countsByOrder, StatsConstants.topSentenceLimit),
    );
  }

  /// 今日
  static RangeStats today(Map<String, DailyStats> days, DateTime now) =>
      range(days, now, now);

  /// 近 7 天：今日 + 前 6 个自然日（滚动窗口，含今日）
  static RangeStats recent7(Map<String, DailyStats> days, DateTime now) =>
      range(days, DateUtil.addDays(now, -6), now);

  /// 本复习阶段
  ///
  /// - 未设置阶段 → 回退为「全部历史」（A7）
  /// - 结束日在未来 → 只统计到今天（未来的日子不可能有数据）
  static RangeStats stage(
    Map<String, DailyStats> days,
    StudySettings settings,
    DateTime now,
  ) {
    final start = settings.stageStart;
    final end = settings.stageEnd;
    if (start == null || end == null) {
      if (days.isEmpty) return const RangeStats();
      final dates = days.keys.toList()..sort();
      final firstDate =
          DateUtil.parseDate(dates.first) ?? DateUtil.dateOnly(now);
      return range(days, firstDate, now);
    }
    final to = DateUtil.dayDiff(end, now) > 0 ? DateUtil.dateOnly(now) : end;
    return range(days, start, to);
  }

  /// 学习天数：历史上有「听力时长 ≥ 10 秒」的自然日总数
  static int learningDays(Map<String, DailyStats> days) {
    var total = 0;
    for (final daily in days.values) {
      if (daily.listeningSeconds >= StatsConstants.studyDayMinSeconds) total++;
    }
    return total;
  }

  /// 最长连续学习天数
  static int maxStreak(Map<String, DailyStats> days) {
    final studyDates = <DateTime>[];
    for (final daily in days.values) {
      if (daily.listeningSeconds < StatsConstants.studyDayMinSeconds) continue;
      final parsed = DateUtil.parseDate(daily.date);
      if (parsed != null) studyDates.add(parsed);
    }
    if (studyDates.isEmpty) return 0;
    studyDates.sort();

    var longest = 1;
    var current = 1;
    for (var index = 1; index < studyDates.length; index++) {
      if (DateUtil.dayDiff(studyDates[index], studyDates[index - 1]) == 1) {
        current++;
      } else {
        current = 1;
      }
      if (current > longest) longest = current;
    }
    return longest;
  }

  /// Top N：次数降序，次数相同按句子编号升序
  static List<MapEntry<int, int>> topN(Map<int, int> counts, int n) {
    final entries = counts.entries.where((entry) => entry.value > 0).toList()
      ..sort((a, b) {
        final compared = b.value.compareTo(a.value);
        return compared != 0 ? compared : a.key.compareTo(b.key);
      });
    if (entries.length <= n) return entries;
    return entries.sublist(0, n);
  }

  /// 累计时长最大的小时（并列取较早的小时）；无数据返回 null
  static int? bestHour(Map<int, int> hourSeconds) {
    int? bestKey;
    var bestValue = 0;
    final hours = hourSeconds.keys.toList()..sort();
    for (final hour in hours) {
      final value = hourSeconds[hour] ?? 0;
      if (value > bestValue) {
        bestValue = value;
        bestKey = hour;
      }
    }
    return bestKey;
  }

  /// 按句子等级聚合计次（报告屏 6 使用）
  static Map<int, int> countByLevel(
    Map<int, int> countsByOrder,
    Map<int, int> levelOfOrder,
  ) {
    final result = <int, int>{};
    countsByOrder.forEach((order, count) {
      final level = levelOfOrder[order];
      if (level == null) return;
      result[level] = (result[level] ?? 0) + count;
    });
    return result;
  }
}
