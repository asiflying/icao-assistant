import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/constants/stats_constants.dart';
import '../core/utils/date_util.dart';
import '../data/models/stats_models.dart';

/// 学习统计持久化
///
/// 存储结构（`docs/architecture-v3.0.1.md` §3.2）：
/// - 每日一条：`stats_day_yyyy-MM-dd` → `{listeningSeconds, launchCount,
///   sentenceCount, hourlySeconds, sentenceCounts}`
/// - 单句累计：`stats_sentences_v1` → `{"12": {playCount, lastPlayedAt}}`
/// - 进入次数去重时间戳：`stats_last_launch_ms`
///
/// 为什么「一天一 key」而不是单个大 blob：采集器每 5 秒落盘一次，
/// 单 blob 会把 365 天的数据全量重写；一天一 key 时 5 秒只重写当日
/// （约 400B），句子 blob 仅在计次后置脏，写盘压力与耗电都可控。
class StatsStore {
  SharedPreferences? _prefs;

  final Map<String, DailyStats> _days = <String, DailyStats>{};
  final Map<int, SentenceStats> _sentences = <int, SentenceStats>{};

  /// 待写盘的日期集合（只重写这些 key）
  final Set<String> _dirtyDates = <String>{};

  /// 不足 1 秒的毫秒余数：位置流每次增量约 200ms，
  /// 若逐次取整为秒会全部丢失（每段 0 秒），必须跨段累计后再取整。
  int _pendingMs = 0;

  bool _sentencesDirty = false;
  bool _launchDirty = false;
  bool _isLoaded = false;
  int _lastLaunchMs = 0;
  DateTime? _lastFlushAt;

  /// 是否已完成首次读盘
  bool get isLoaded => _isLoaded;

  /// 是否有待写盘的改动
  bool get hasDirty =>
      _dirtyDates.isNotEmpty || _sentencesDirty || _launchDirty;

  /// 全部日记录（只读快照）
  Map<String, DailyStats> get days => Map<String, DailyStats>.unmodifiable(_days);

  /// 全部单句统计（只读快照）
  Map<int, SentenceStats> get sentences =>
      Map<int, SentenceStats>.unmodifiable(_sentences);

  /// 取某日记录（无记录返回 null）
  DailyStats? daily(String date) => _days[date];

  /// 取某句累计（无记录返回 null）
  SentenceStats? sentence(int order) => _sentences[order];

  /// 从 SharedPreferences 读取全部统计
  Future<void> load() async {
    if (_isLoaded) return;
    _prefs ??= await SharedPreferences.getInstance();

    final dayKeys = _prefs!
        .getKeys()
        .where((key) => key.startsWith(AppConstants.keyStatsDayPrefix));
    for (final key in dayKeys) {
      final raw = _prefs!.getString(key);
      if (raw == null || raw.isEmpty) continue;
      final date = key.substring(AppConstants.keyStatsDayPrefix.length);
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        _days[date] = DailyStats.fromJson(date, decoded.cast<String, dynamic>());
      } catch (error) {
        // 单日数据损坏只丢弃该日，不影响其他自然日（PRD §7.2）
        debugPrint('[统计] 日数据损坏，已忽略 $date：$error');
      }
    }

    final rawSentences = _prefs!.getString(AppConstants.keyStatsSentences);
    if (rawSentences != null && rawSentences.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSentences);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            final order = int.tryParse('$key');
            if (order == null || value is! Map) return;
            _sentences[order] = SentenceStats.fromJson(
              order,
              value.cast<String, dynamic>(),
            );
          });
        }
      } catch (error) {
        debugPrint('[统计] 句子统计数据损坏，已忽略：$error');
      }
    }

    _lastLaunchMs = _prefs!.getInt(AppConstants.keyStatsLastLaunchMs) ?? 0;
    _isLoaded = true;
    debugPrint('[统计] 已加载 ${_days.length} 天 / ${_sentences.length} 句');
  }

  /// 丢弃内存快照并重新读盘（用户数据导入后刷新统计用）
  ///
  /// 为什么不能直接调 [load]：它带 `_isLoaded` 短路，导入后内存里还是旧数据。
  /// 这里先把内存态清干净再读，避免旧日记录与新文件残留合并。
  Future<void> reload() async {
    _days.clear();
    _sentences.clear();
    _dirtyDates.clear();
    _pendingMs = 0;
    _sentencesDirty = false;
    _launchDirty = false;
    _lastLaunchMs = 0;
    _lastFlushAt = null;
    _isLoaded = false;
    await load();
  }

  /// 累加一段听力时长
  ///
  /// [segmentStart] 为该段增量的**实际起始时刻**，用于归属自然日与小时；
  /// [ms] 为该段墙钟毫秒。跨零点的一段按 `[segmentStart, segmentStart+ms)`
  /// 与零点求交后切分到两天（§6.1）。
  void addListening(DateTime segmentStart, int ms) {
    if (ms <= 0) return;
    var remaining = ms;
    var cursor = segmentStart;
    while (remaining > 0) {
      final dayEnd = DateUtil.addDays(DateUtil.dateOnly(cursor), 1);
      final untilMidnight = dayEnd.difference(cursor).inMilliseconds;
      // untilMidnight <= 0 说明 cursor 恰在零点边界，直接切到下一自然日
      final chunk = untilMidnight <= 0
          ? remaining
          : (remaining < untilMidnight ? remaining : untilMidnight);
      _addChunk(cursor, chunk);
      remaining -= chunk;
      cursor = cursor.add(Duration(milliseconds: chunk));
    }
    _lastFlushAt ??= DateTime.now();
  }

  /// 把一段（不跨零点）增量累加到「起始时刻所在的日 + 小时」
  void _addChunk(DateTime start, int ms) {
    if (ms <= 0) return;
    final date = DateUtil.formatDate(start);
    final previous = _days[date] ?? DailyStats.empty(date);

    // 毫秒余数跨段累计，避免 200ms 采样被逐次取整为 0 秒
    final totalMs = ms + _pendingMs;
    final wholeSeconds = totalMs ~/ 1000;
    _pendingMs = totalMs % 1000;
    if (wholeSeconds <= 0) return;

    final hourly = Map<int, int>.of(previous.hourlySeconds);
    hourly[start.hour] = (hourly[start.hour] ?? 0) + wholeSeconds;

    _days[date] = previous.copyWith(
      listeningSeconds: previous.listeningSeconds + wholeSeconds,
      hourlySeconds: hourly,
    );
    _dirtyDates.add(date);
  }

  /// 计入一次「进入软件」；30 秒内重复调用不计数
  bool incrementLaunch(DateTime at) {
    final nowMs = at.millisecondsSinceEpoch;
    if (nowMs - _lastLaunchMs < StatsConstants.launchDedupMs) return false;
    _lastLaunchMs = nowMs;
    _launchDirty = true;

    final date = DateUtil.formatDate(at);
    final previous = _days[date] ?? DailyStats.empty(date);
    _days[date] = previous.copyWith(launchCount: previous.launchCount + 1);
    _dirtyDates.add(date);
    return true;
  }

  /// 计入一次单句收听
  ///
  /// 单句累计与当日 `sentenceCounts` / `sentenceCount` 双写，
  /// 保证 `sentenceCount == Σ sentenceCounts.values` 恒等。
  void incrementSentence(int order, DateTime at) {
    final previous = _sentences[order] ??
        SentenceStats(blueBookOrder: order, playCount: 0, lastPlayedAt: 0);
    _sentences[order] = previous.copyWith(
      playCount: previous.playCount + 1,
      lastPlayedAt: at.millisecondsSinceEpoch,
    );
    _sentencesDirty = true;

    final date = DateUtil.formatDate(at);
    final day = _days[date] ?? DailyStats.empty(date);
    final counts = Map<int, int>.of(day.sentenceCounts);
    counts[order] = (counts[order] ?? 0) + 1;
    _days[date] = day.copyWith(
      sentenceCount: day.sentenceCount + 1,
      sentenceCounts: counts,
    );
    _dirtyDates.add(date);
  }

  /// 按 5 秒节流落盘
  Future<void> flushIfNeeded() async {
    if (!hasDirty) return;
    final last = _lastFlushAt;
    if (last != null &&
        DateTime.now().difference(last).inMilliseconds <
            StatsConstants.flushIntervalMs) {
      return;
    }
    await flush();
  }

  /// 立即落盘（[force] 为 true 时忽略节流，但无脏数据仍直接返回）
  Future<void> flush({bool force = false}) async {
    if (!_isLoaded || !hasDirty) return;
    _prefs ??= await SharedPreferences.getInstance();

    for (final date in _dirtyDates.toList()) {
      final day = _days[date];
      if (day == null) {
        _dirtyDates.remove(date);
        continue;
      }
      await _prefs!.setString(
        AppConstants.statsDayKey(date),
        jsonEncode(day.toJson()),
      );
      _dirtyDates.remove(date);
    }

    if (_sentencesDirty) {
      final payload = <String, dynamic>{
        for (final entry in _sentences.entries) '${entry.key}': entry.value.toJson(),
      };
      await _prefs!.setString(
        AppConstants.keyStatsSentences,
        jsonEncode(payload),
      );
      _sentencesDirty = false;
    }

    if (_launchDirty) {
      await _prefs!.setInt(AppConstants.keyStatsLastLaunchMs, _lastLaunchMs);
      _launchDirty = false;
    }

    _lastFlushAt = DateTime.now();
    debugPrint('[统计] 已落盘：${_dirtyCountLabel(force)}');
  }

  String _dirtyCountLabel(bool force) =>
      '${_days.length} 天快照 / force=$force';

  /// 清除全部统计
  ///
  /// 只删统计相关的 key：收藏夹（`favorite_folders_v3`）、学习设置
  /// （`exam_date` / `stage_*`）、播放与主题偏好全部保留（R-10②）。
  Future<void> clearAll() async {
    _prefs ??= await SharedPreferences.getInstance();
    final dayKeys = _prefs!
        .getKeys()
        .where((key) => key.startsWith(AppConstants.keyStatsDayPrefix))
        .toList();
    for (final key in dayKeys) {
      await _prefs!.remove(key);
    }
    await _prefs!.remove(AppConstants.keyStatsSentences);
    await _prefs!.remove(AppConstants.keyStatsLastLaunchMs);

    _days.clear();
    _sentences.clear();
    _dirtyDates.clear();
    _pendingMs = 0;
    _sentencesDirty = false;
    _launchDirty = false;
    _lastLaunchMs = 0;
    _lastFlushAt = null;
    debugPrint('[统计] 已清除全部统计（保留设置与收藏夹）');
  }
}
