import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/stats_constants.dart';
import 'package:icao_assistant/data/models/stats_models.dart';
import 'package:icao_assistant/data/models/study_settings.dart';
import 'package:icao_assistant/services/stats_aggregator.dart';

/// 统计聚合口径测试（PRD §6）
void main() {
  final days = <String, DailyStats>{
    '2026-05-13': const DailyStats(
      date: '2026-05-13',
      listeningSeconds: 600,
      launchCount: 2,
      sentenceCount: 5,
      hourlySeconds: <int, int>{20: 400, 21: 200},
      sentenceCounts: <int, int>{10: 3, 20: 2},
    ),
    '2026-05-14': const DailyStats(
      date: '2026-05-14',
      listeningSeconds: StatsConstants.studyDayMinSeconds - 1,
      launchCount: 1,
    ),
    '2026-05-18': const DailyStats(
      date: '2026-05-18',
      listeningSeconds: 1800,
      launchCount: 1,
      sentenceCount: 2,
      hourlySeconds: <int, int>{20: 1800},
      sentenceCounts: <int, int>{20: 1, 30: 1},
    ),
    '2026-05-19': const DailyStats(
      date: '2026-05-19',
      listeningSeconds: 300,
      launchCount: 3,
      sentenceCount: 1,
      hourlySeconds: <int, int>{9: 300},
      sentenceCounts: <int, int>{10: 1},
    ),
  };
  final now = DateTime(2026, 5, 19);

  test('today 只聚合今日', () {
    final result = StatsAggregator.today(days, now);
    expect(result.listening, const Duration(seconds: 300));
    expect(result.launchCount, 3);
    expect(result.sentenceCount, 1);
    expect(result.distinctSentences, 1);
    expect(result.activeDays, 1);
  });

  test('recent7 是「今日 + 前 6 天」的滚动窗口', () {
    final result = StatsAggregator.recent7(days, now);
    // 5-13 起 7 天 = 5-13 ~ 5-19
    expect(result.listening, const Duration(seconds: 600 + 9 + 1800 + 300));
    expect(result.launchCount, 2 + 1 + 1 + 3);
    expect(result.activeDays, 4);
  });

  test('大于 1.5 秒增量阈值不在聚合层出现（阈值只在采集层生效）', () {
    // 这里仅验证区间聚合不会对逐日时长做额外折算：0.8x 场景由采集层按墙钟写入
    final result = StatsAggregator.range(days, now, now);
    expect(result.listening.inSeconds, 300);
  });

  test('学习天数门槛：≥10 秒才算学习日', () {
    // 5-14 只有 9 秒，不计入
    expect(StatsAggregator.learningDays(days), 3);
  });

  test('最长连续学习天数', () {
    // 学习日：5-13、5-18、5-19 → 最长连续 2
    expect(StatsAggregator.maxStreak(days), 2);
  });

  test('阶段未设置时回退为全部历史', () {
    final result = StatsAggregator.stage(days, const StudySettings(), now);
    expect(result.listening.inSeconds, 600 + 9 + 1800 + 300);
    expect(result.activeDays, 4);
  });

  test('阶段结束日在未来时只统计到今天', () {
    final settings = StudySettings(
      stageStart: DateTime(2026, 5, 18),
      stageEnd: DateTime(2026, 6, 30),
    );
    final result = StatsAggregator.stage(days, settings, now);
    expect(result.listening.inSeconds, 1800 + 300);
    expect(result.activeDays, 2);
  });

  test('空区间返回空结果且不抛异常', () {
    final result = StatsAggregator.range(days, now, DateTime(2026, 5, 1));
    expect(result.isEmpty, isTrue);
  });

  test('topN 次数降序、同次数编号升序', () {
    final top = StatsAggregator.topN(
      <int, int>{40: 2, 10: 2, 30: 5, 20: 1},
      3,
    );
    expect(top.map((entry) => entry.key).toList(), <int>[30, 10, 40]);
    expect(top.first.value, 5);
  });

  test('bestHour 取累计时长最大的小时，并列取较早小时', () {
    expect(StatsAggregator.bestHour(<int, int>{20: 500, 21: 800}), 21);
    expect(StatsAggregator.bestHour(<int, int>{21: 800, 20: 800}), 20);
    expect(StatsAggregator.bestHour(const <int, int>{}), isNull);
  });

  test('countByLevel 按等级归并计次', () {
    final result = StatsAggregator.countByLevel(
      <int, int>{10: 3, 20: 2, 30: 1},
      <int, int>{10: 4, 20: 3, 30: 3},
    );
    expect(result, <int, int>{4: 3, 3: 3});
  });

  test('Duration 秒数聚合与格式化口径一致', () {
    final result = StatsAggregator.range(days, now, now);
    expect(result.listening.inSeconds, 300);
    expect(result.isEmpty, isFalse);
  });
}
