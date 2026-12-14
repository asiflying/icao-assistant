import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/providers/stats_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「清除学习统计」的派生指标归零（PRD §5.4 / R-10②）
///
/// store 层的 key 清理已由 `stats_store_edges_test.dart` 覆盖；
/// 这里验证**用户看得见的五个指标**全部归零：
/// 今日 / 近 7 天 / 本阶段 / 学习天数 / 单句收听次数。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('clearAll 后今日 / 近 7 天 / 阶段 / 学习天数 / 单句次数全部归零', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final store = container.read(statsStoreProvider);
    await store.load();
    final now = DateTime.now();
    store.addListening(now, 120000); // 今日 120s
    store.addListening(now.subtract(const Duration(days: 1)), 60000); // 昨天 60s
    store.incrementSentence(10, now);
    store.incrementSentence(10, now);
    container.read(statsProvider.notifier).refresh();

    // 前置：数据确实生效（避免「本来就是 0」的假通过）
    expect(container.read(todayStatsProvider).listening, const Duration(minutes: 2));
    expect(
      container.read(recent7StatsProvider).listening,
      const Duration(minutes: 3),
    );
    expect(
      container.read(stageStatsProvider).listening,
      const Duration(minutes: 3),
    );
    expect(container.read(learningDaysProvider).total, 2);
    expect(container.read(sentencePlayCountProvider(10)), 2);

    await container.read(statsProvider.notifier).clearAll();

    expect(container.read(todayStatsProvider).listening, Duration.zero);
    expect(container.read(todayStatsProvider).sentenceCount, 0);
    expect(container.read(todayStatsProvider).launchCount, 0);
    expect(container.read(recent7StatsProvider).listening, Duration.zero);
    expect(container.read(stageStatsProvider).listening, Duration.zero);
    expect(container.read(learningDaysProvider).total, 0);
    expect(container.read(learningDaysProvider).streak, 0);
    expect(container.read(sentencePlayCountProvider(10)), 0);
    // 清除后不应停留在「未读盘」占位态（UI 会一直显示 —）
    expect(container.read(statsProvider).isLoaded, isTrue);
  });

  test('clearAll 后可继续累加，指标从 0 重新增长', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final store = container.read(statsStoreProvider);
    await store.load();
    store.addListening(DateTime.now(), 30000);
    container.read(statsProvider.notifier).refresh();

    await container.read(statsProvider.notifier).clearAll();
    expect(container.read(todayStatsProvider).listening, Duration.zero);

    store.addListening(DateTime.now(), 5000);
    container.read(statsProvider.notifier).refresh();
    expect(
      container.read(todayStatsProvider).listening,
      const Duration(seconds: 5),
    );
  });
}
