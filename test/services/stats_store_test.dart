import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/services/stats_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 统计存储测试
///
/// 覆盖验收点 ⑧（跨零点切分）与 ⑨（clearAll 保留设置与收藏夹），
/// 以及「单句计次双写」「进入次数 30 秒去重」。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('跨零点：23:59:58 加 4 秒 → 两天各 2 秒', () async {
    final store = StatsStore();
    await store.load();

    store.addListening(DateTime(2026, 5, 19, 23, 59, 58), 4000);

    expect(store.daily('2026-05-19')?.listeningSeconds, 2);
    expect(store.daily('2026-05-20')?.listeningSeconds, 2);
    // 小时归属按段起始时刻
    expect(store.daily('2026-05-19')?.hourlySeconds[23], 2);
    expect(store.daily('2026-05-20')?.hourlySeconds[0], 2);
  });

  test('不足 1 秒的采样会跨段累计（200ms × 5 → 1 秒）', () async {
    final store = StatsStore();
    await store.load();

    for (var index = 0; index < 5; index++) {
      store.addListening(DateTime(2026, 5, 19, 20), 200);
    }

    expect(store.daily('2026-05-19')?.listeningSeconds, 1);
  });

  test('单句计次同时写单句 blob 与当日句次（恒等）', () async {
    final store = StatsStore();
    await store.load();

    store.incrementSentence(10, DateTime(2026, 5, 19, 20, 30));
    store.incrementSentence(10, DateTime(2026, 5, 19, 20, 31));
    store.incrementSentence(20, DateTime(2026, 5, 19, 20, 32));

    final daily = store.daily('2026-05-19')!;
    expect(daily.sentenceCount, 3);
    expect(daily.sentenceCounts[10], 2);
    expect(daily.sentenceCounts[20], 1);
    expect(daily.sentenceCount,
        daily.sentenceCounts.values.fold<int>(0, (sum, value) => sum + value));
    expect(store.sentence(10)?.playCount, 2);
    expect(store.sentence(10)?.lastPlayedAt, isNot(0));
  });

  test('进入次数 30 秒内去重', () async {
    final store = StatsStore();
    await store.load();

    final first = DateTime(2026, 5, 19, 9);
    expect(store.incrementLaunch(first), isTrue);
    expect(
      store.incrementLaunch(first.add(const Duration(seconds: 29))),
      isFalse,
    );
    expect(
      store.incrementLaunch(first.add(const Duration(seconds: 31))),
      isTrue,
    );
    expect(store.daily('2026-05-19')?.launchCount, 2);
  });

  test('flush 后重新读盘数据一致', () async {
    final store = StatsStore();
    await store.load();
    store.addListening(DateTime(2026, 5, 19, 20), 60000);
    store.incrementSentence(10, DateTime(2026, 5, 19, 20));
    store.incrementLaunch(DateTime(2026, 5, 19, 20));
    await store.flush(force: true);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(AppConstants.statsDayKey('2026-05-19')),
      isNotNull,
    );
    expect(prefs.getString(AppConstants.keyStatsSentences), isNotNull);

    final reloaded = StatsStore();
    await reloaded.load();
    expect(reloaded.daily('2026-05-19')?.listeningSeconds, 60);
    expect(reloaded.sentence(10)?.playCount, 1);
    expect(reloaded.daily('2026-05-19')?.launchCount, 1);
  });

  test('日数据损坏只丢弃该日，不影响其他日', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.statsDayKey('2026-05-18'): '{坏JSON',
      AppConstants.statsDayKey('2026-05-19'): '{"listeningSeconds":42}',
    });

    final store = StatsStore();
    await store.load();

    expect(store.daily('2026-05-18'), isNull);
    expect(store.daily('2026-05-19')?.listeningSeconds, 42);
  });

  test('clearAll 只清统计，保留学习设置与收藏夹', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyExamDate: '2027-06-19',
      AppConstants.keyFavoriteFolders: '[]',
    });

    final store = StatsStore();
    await store.load();
    store.addListening(DateTime(2026, 5, 19, 20), 60000);
    store.incrementSentence(10, DateTime(2026, 5, 19, 20));
    await store.flush(force: true);

    await store.clearAll();

    expect(store.days, isEmpty);
    expect(store.sentences, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppConstants.keyExamDate), '2027-06-19');
    expect(prefs.getString(AppConstants.keyFavoriteFolders), '[]');
    expect(
      prefs.getString(AppConstants.statsDayKey('2026-05-19')),
      isNull,
    );
    expect(prefs.getString(AppConstants.keyStatsSentences), isNull);
  });
}
