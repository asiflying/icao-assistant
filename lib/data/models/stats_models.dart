/// 学习统计的数据模型
///
/// 三层结构：
/// - [DailyStats]：一天一条记录（key = `stats_day_yyyy-MM-dd`）
/// - [SentenceStats]：单句累计（单 blob `stats_sentences_v1`）
/// - [RangeStats]：区间聚合结果（纯内存派生，不落库）
///
/// 日记录在 PRD §6.8 规定的 4 个字段之外**追加** `hourlySeconds` 与
/// `sentenceCounts`：报告屏 5（最活跃时段）、屏 3（去重句数）、屏 6（按等级
/// 计次）都无法从「日聚合」反推，只能按小时 / 按句落盘。
/// 追加不改既有 4 字段语义，且 `sentenceCount == Σ sentenceCounts.values`
/// 由写入方双写保证恒等。
library;

/// 每日统计（不可变）
class DailyStats {
  /// 日期（`yyyy-MM-dd`）。由 key 推导，冗余保存便于派生对象自描述。
  final String date;

  /// 当日听力时长（秒）
  final int listeningSeconds;

  /// 当日进入软件次数
  final int launchCount;

  /// 当日听句数（= Σ [sentenceCounts] 值，含同一句重复听）
  final int sentenceCount;

  /// 当日按小时的听力秒数（只保存非零小时，key = 0..23）
  final Map<int, int> hourlySeconds;

  /// 当日按句的计次（key = blueBookOrder）
  final Map<int, int> sentenceCounts;

  const DailyStats({
    required this.date,
    this.listeningSeconds = 0,
    this.launchCount = 0,
    this.sentenceCount = 0,
    this.hourlySeconds = const <int, int>{},
    this.sentenceCounts = const <int, int>{},
  });

  /// 该日的空记录（用于首次写入时作为基线）
  factory DailyStats.empty(String date) => DailyStats(date: date);

  /// 从 JSON 构造
  ///
  /// 任何非法字段都降级为 0 / 空集合，保证「某天数据损坏」不会
  /// 连带影响其他自然日。
  factory DailyStats.fromJson(String date, Map<String, dynamic> json) {
    return DailyStats(
      date: date,
      listeningSeconds: _asInt(json['listeningSeconds']),
      launchCount: _asInt(json['launchCount']),
      sentenceCount: _asInt(json['sentenceCount']),
      hourlySeconds: _asIntMap(json['hourlySeconds']),
      sentenceCounts: _asIntMap(json['sentenceCounts']),
    );
  }

  /// 序列化。`date` 不写入 value（由 key 承担），避免两处不一致。
  Map<String, dynamic> toJson() => <String, dynamic>{
        'listeningSeconds': listeningSeconds,
        'launchCount': launchCount,
        'sentenceCount': sentenceCount,
        if (hourlySeconds.isNotEmpty)
          'hourlySeconds': <String, int>{
            for (final entry in hourlySeconds.entries) '${entry.key}': entry.value,
          },
        if (sentenceCounts.isNotEmpty)
          'sentenceCounts': <String, int>{
            for (final entry in sentenceCounts.entries) '${entry.key}': entry.value,
          },
      };

  DailyStats copyWith({
    int? listeningSeconds,
    int? launchCount,
    int? sentenceCount,
    Map<int, int>? hourlySeconds,
    Map<int, int>? sentenceCounts,
  }) {
    return DailyStats(
      date: date,
      listeningSeconds: listeningSeconds ?? this.listeningSeconds,
      launchCount: launchCount ?? this.launchCount,
      sentenceCount: sentenceCount ?? this.sentenceCount,
      hourlySeconds: hourlySeconds ?? this.hourlySeconds,
      sentenceCounts: sentenceCounts ?? this.sentenceCounts,
    );
  }

  static int _asInt(Object? value) => value is num ? value.toInt() : 0;

  /// `{"20": 480}` → `{20: 480}`；非法 key 直接忽略
  static Map<int, int> _asIntMap(Object? value) {
    if (value is! Map) return const <int, int>{};
    final result = <int, int>{};
    value.forEach((key, item) {
      final parsedKey = key is num ? key.toInt() : int.tryParse('$key');
      if (parsedKey == null) return;
      if (item is num) result[parsedKey] = item.toInt();
    });
    return result;
  }
}

/// 单句累计统计（不可变）
class SentenceStats {
  /// 句子标识（小蓝本顺序）
  final int blueBookOrder;

  /// 累计收听次数
  final int playCount;

  /// 最后一次收听时刻（epoch 毫秒）
  final int lastPlayedAt;

  const SentenceStats({
    required this.blueBookOrder,
    this.playCount = 0,
    this.lastPlayedAt = 0,
  });

  factory SentenceStats.fromJson(int order, Map<String, dynamic> json) {
    final countRaw = json['playCount'];
    final lastRaw = json['lastPlayedAt'];
    return SentenceStats(
      blueBookOrder: order,
      playCount: countRaw is num ? countRaw.toInt() : 0,
      lastPlayedAt: lastRaw is num ? lastRaw.toInt() : 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'playCount': playCount,
        'lastPlayedAt': lastPlayedAt,
      };

  SentenceStats copyWith({int? playCount, int? lastPlayedAt}) {
    return SentenceStats(
      blueBookOrder: blueBookOrder,
      playCount: playCount ?? this.playCount,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
    );
  }
}

/// 区间聚合结果（不可变，纯派生）
class RangeStats {
  /// 区间听力时长
  final Duration listening;

  /// 区间进入次数合计
  final int launchCount;

  /// 区间听句数合计（含重复）
  final int sentenceCount;

  /// 区间涉及的不同句子数
  final int distinctSentences;

  /// 区间内有进入次数或有播放记录的自然日数
  final int activeDays;

  /// 区间内达到「学习日」门槛的自然日数
  final int studyDays;

  /// 历史（不受区间限制）最长连续学习天数
  final int maxStreak;

  /// 区间按小时累计秒数（key = 0..23）
  final Map<int, int> hourSeconds;

  /// 区间按句计次（key = blueBookOrder）
  final Map<int, int> countsByOrder;

  /// 区间 Top N 句子（次数降序、同次数编号升序）
  final List<MapEntry<int, int>> topSentences;

  const RangeStats({
    this.listening = Duration.zero,
    this.launchCount = 0,
    this.sentenceCount = 0,
    this.distinctSentences = 0,
    this.activeDays = 0,
    this.studyDays = 0,
    this.maxStreak = 0,
    this.hourSeconds = const <int, int>{},
    this.countsByOrder = const <int, int>{},
    this.topSentences = const <MapEntry<int, int>>[],
  });

  /// 完全空白的区间（用于尚未加载完成时的占位）
  static const RangeStats empty = RangeStats();

  /// 是否没有任何记录（用于空态判断）
  bool get isEmpty => listening == Duration.zero && sentenceCount == 0 && launchCount == 0;
}
