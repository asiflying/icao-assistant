import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/services/stats_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 统计存储边界测试
///
/// 覆盖已有 `stats_store_test.dart` 之外的三块口径：
/// - 5 秒落盘节流（崩溃最多丢 5 秒）与 force 立即落盘（进入后台）
/// - 无脏数据时 flush 不写盘（避免空转 I/O）
/// - clearAll 的保留清单：收藏夹 / 考试日期 / 阶段区间 / 主题 / 播放偏好
///   全部必须存活，统计相关 key 必须清空
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('距首个采样不足 5 秒时 flushIfNeeded 不落盘（节流生效）', () async {
    final store = StatsStore();
    await store.load();
    final date = _dateOf(DateTime.now());

    store.addListening(DateTime.now(), 3000);
    await store.flushIfNeeded();

    final prefs = await SharedPreferences.getInstance();
    expect(store.hasDirty, isTrue, reason: '内存里仍应是脏的');
    expect(
      prefs.getString(AppConstants.statsDayKey(date)),
      isNull,
      reason: '5 秒节流窗口内不应写盘（否则每 200ms 采样都会触发一次 I/O）',
    );
  });

  test('flush(force: true) 忽略节流，立即落盘（进入后台/退出前调用）', () async {
    final store = StatsStore();
    await store.load();
    final date = _dateOf(DateTime.now());

    store.addListening(DateTime.now(), 3000);
    await store.flush(force: true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppConstants.statsDayKey(date)), isNotNull);
    expect(store.hasDirty, isFalse, reason: '落盘后脏标记必须清零');

    final reloaded = StatsStore();
    await reloaded.load();
    expect(reloaded.daily(date)?.listeningSeconds, 3);
  });

  test('无脏数据时 flush 不产生任何写盘', () async {
    final store = StatsStore();
    await store.load();

    expect(store.hasDirty, isFalse);
    await store.flush(force: true);
    await store.flushIfNeeded();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });

  test('clearAll 清空统计但保留收藏夹 / 考试日期 / 阶段 / 主题 / 播放偏好', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders: '[{"id":"default","name":"我的收藏"}]',
      AppConstants.keyExamDate: '2027-06-19',
      AppConstants.keyStageStart: '2026-05-01',
      AppConstants.keyStageEnd: '2026-06-01',
      AppConstants.keyThemeMode: 'dark',
      AppConstants.keyThemeSeedMode: 'custom',
      AppConstants.keyThemeSeedValue: 0xFF123456,
      AppConstants.keyPlayMode: 'loopCurrent',
      AppConstants.keySpeed: 1.5,
      AppConstants.keySortMode: 'level',
      AppConstants.keyLastPlayedIndex: 12,
      AppConstants.keyExportScope: 'both',
    });

    final store = StatsStore();
    await store.load();
    store.addListening(DateTime.now(), 42000);
    store.incrementSentence(10, DateTime.now());
    store.incrementLaunch(DateTime.now());
    await store.flush(force: true);

    await store.clearAll();
    expect(store.days, isEmpty);
    expect(store.sentences, isEmpty);
    expect(store.hasDirty, isFalse);

    final prefs = await SharedPreferences.getInstance();
    // 统计 key 必须消失
    final statsKeys = prefs
        .getKeys()
        .where((key) => key.startsWith(AppConstants.keyStatsDayPrefix));
    expect(statsKeys, isEmpty);
    expect(prefs.getString(AppConstants.keyStatsSentences), isNull);
    expect(prefs.getInt(AppConstants.keyStatsLastLaunchMs), isNull);

    // 非统计 key 必须原样保留
    expect(
      prefs.getString(AppConstants.keyFavoriteFolders),
      '[{"id":"default","name":"我的收藏"}]',
    );
    expect(prefs.getString(AppConstants.keyExamDate), '2027-06-19');
    expect(prefs.getString(AppConstants.keyStageStart), '2026-05-01');
    expect(prefs.getString(AppConstants.keyStageEnd), '2026-06-01');
    expect(prefs.getString(AppConstants.keyThemeMode), 'dark');
    expect(prefs.getString(AppConstants.keyThemeSeedMode), 'custom');
    expect(prefs.getInt(AppConstants.keyThemeSeedValue), 0xFF123456);
    expect(prefs.getString(AppConstants.keyPlayMode), 'loopCurrent');
    expect(prefs.getDouble(AppConstants.keySpeed), 1.5);
    expect(prefs.getString(AppConstants.keySortMode), 'level');
    expect(prefs.getInt(AppConstants.keyLastPlayedIndex), 12);
    expect(prefs.getString(AppConstants.keyExportScope), 'both');
  });

  test('clearAll 后再累计，得到全新数据（不残留上一次的单句统计）', () async {
    final store = StatsStore();
    await store.load();
    store.incrementSentence(10, DateTime.now());
    await store.flush(force: true);
    await store.clearAll();

    const order = 10;
    expect(store.sentence(order), isNull);

    store.incrementSentence(order, DateTime.now());
    expect(store.sentence(order)?.playCount, 1, reason: '清除后重新从 1 开始');
  });
}

String _dateOf(DateTime moment) {
  final month = moment.month.toString().padLeft(2, '0');
  final day = moment.day.toString().padLeft(2, '0');
  return '${moment.year}-$month-$day';
}
