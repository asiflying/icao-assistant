import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/stats_models.dart';
import '../services/stats_aggregator.dart';
import '../services/stats_collector.dart';
import '../services/stats_store.dart';
import 'audio_player_provider.dart';
import 'clock_provider.dart';
import 'settings_provider.dart';
import 'study_settings_provider.dart';

/// 统计数据快照（不可变）
class StatsState {
  /// 是否已完成首次读盘（UI 用它决定显示 `—` 还是真实值，避免闪 0）
  final bool isLoaded;

  /// 全部日记录（key = `yyyy-MM-dd`）
  final Map<String, DailyStats> days;

  /// 全部单句累计（key = blueBookOrder）
  final Map<int, SentenceStats> sentences;

  const StatsState({
    this.isLoaded = false,
    this.days = const <String, DailyStats>{},
    this.sentences = const <int, SentenceStats>{},
  });

  /// 取某句累计（无记录返回 null）
  SentenceStats? sentence(int order) => sentences[order];
}

/// 统计状态管理
///
/// 只做「读盘 → 快照」「清除」「进入次数计数」三件事；
/// 派生指标全部交给 [StatsAggregator]（纯函数，便于验证口径）。
class StatsNotifier extends Notifier<StatsState> {
  /// 容器是否已释放
  ///
  /// Riverpod 2.x 的 `Ref` 没有 `mounted`（3.0 才有），故用 `ref.onDispose`
  /// 立旗，避免异步读盘返回后向已释放的容器写 `state`。
  bool _disposed = false;

  @override
  StatsState build() {
    ref.onDispose(() => _disposed = true);
    // build 内禁止 await：异步读盘完成后一次性替换状态
    unawaited(reloadFromDisk());
    return const StatsState();
  }

  /// 重新从磁盘加载（首次启动 / 清除后 / 外部数据变更时）
  Future<void> reloadFromDisk() async {
    final store = ref.read(statsStoreProvider);
    await store.load();
    // 读盘期间容器可能已 dispose（如页面快速退出 + main 预热容器重建）。
    if (_disposed) return;
    refresh();
  }

  /// 同步取存储快照（采集器落盘后调用）
  void refresh() {
    final store = ref.read(statsStoreProvider);
    state = StatsState(
      isLoaded: store.isLoaded,
      days: store.days,
      sentences: store.sentences,
    );
  }

  /// 重新从磁盘读取统计（用户数据导入后立即刷新 UI 用）
  Future<void> reloadFromPrefs() async {
    final store = ref.read(statsStoreProvider);
    await store.reload();
    if (_disposed) return;
    refresh();
  }

  /// 计入一次「进入软件」（30 秒内去重，A5：未接受条款也计入）
  Future<void> recordLaunch() async {
    final store = ref.read(statsStoreProvider);
    if (!store.isLoaded) await store.load();
    if (_disposed) return;
    if (!store.incrementLaunch(DateTime.now())) return;
    refresh();
    unawaited(store.flush(force: true));
  }

  /// 清除全部学习统计（保留收藏夹与偏好设置）
  Future<void> clearAll() async {
    final store = ref.read(statsStoreProvider);
    await store.clearAll();
    if (_disposed) return;
    refresh();
  }
}

/// 统计存储 Provider（常驻，避免重复读盘）
final statsStoreProvider = Provider<StatsStore>((ref) => StatsStore());

/// 统计状态 Provider
final statsProvider =
    NotifierProvider<StatsNotifier, StatsState>(StatsNotifier.new);

/// 学习行为采集器
///
/// 由 `main.dart` 预热（`container.read`），使播放一开始就有采集能力；
/// 内部只读订阅原生 `positionStream`，不修改播放器任何逻辑。
final statsCollectorProvider = Provider<StatsCollector>((ref) {
  final store = ref.watch(statsStoreProvider);
  final collector = StatsCollector(
    store: store,
    player: () => ref.read(audioPlayerProvider.notifier).player,
    playerState: () => ref.read(audioPlayerProvider),
    speed: () => ref.read(settingsProvider).speed,
    onFlushed: () => ref.read(statsProvider.notifier).refresh(),
  );

  // 预热播放器状态机：必须在 attach 前创建，否则拿不到共享的 AudioPlayer 实例
  ref.read(audioPlayerProvider);
  collector.attach();

  ref.listen<int?>(
    audioPlayerProvider.select((state) => state.currentSentence?.blueBookOrder),
    (previous, next) => collector.onSentenceChanged(),
  );
  ref.onDispose(collector.dispose);
  return collector;
});

/// 今日指标
final todayStatsProvider = Provider<RangeStats>((ref) {
  final days = ref.watch(statsProvider.select((state) => state.days));
  final now = ref.watch(clockProvider);
  return StatsAggregator.today(days, now);
});

/// 近 7 天指标（今日 + 前 6 个自然日）
final recent7StatsProvider = Provider<RangeStats>((ref) {
  final days = ref.watch(statsProvider.select((state) => state.days));
  final now = ref.watch(clockProvider);
  return StatsAggregator.recent7(days, now);
});

/// 本复习阶段指标（未设置阶段时回退为全部历史）
final stageStatsProvider = Provider<RangeStats>((ref) {
  final days = ref.watch(statsProvider.select((state) => state.days));
  final settings = ref.watch(studySettingsProvider);
  final now = ref.watch(clockProvider);
  return StatsAggregator.stage(days, settings, now);
});

/// 学习天数与最长连续天数（历史全量）
final learningDaysProvider = Provider<({int total, int streak})>((ref) {
  final days = ref.watch(statsProvider.select((state) => state.days));
  return (
    total: StatsAggregator.learningDays(days),
    streak: StatsAggregator.maxStreak(days),
  );
});

/// 单句收听次数（列表项逐句监听，避免整表重建）
final sentencePlayCountProvider = Provider.family<int, int>((ref, order) {
  return ref.watch(
    statsProvider.select((state) => state.sentences[order]?.playCount ?? 0),
  );
});
