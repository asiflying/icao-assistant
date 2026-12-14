import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/data/models/theme_settings.dart';
import 'package:icao_assistant/providers/folders_provider.dart';
import 'package:icao_assistant/providers/settings_provider.dart';
import 'package:icao_assistant/providers/stats_provider.dart';
import 'package:icao_assistant/providers/study_settings_provider.dart';
import 'package:icao_assistant/providers/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 修订 4 附带要求「导入后即时生效」验收（QA 独立验证）
///
/// `DataBackupSection` 导入成功后依次调用 5 个 Notifier 的 `reloadFromPrefs()`。
/// 这里直接验证这 5 个 reload 是否真的把**刚落盘的值**读进内存状态 ——
/// 如果某个 reload 只是空实现，用户就必须重启才能看到导入结果。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    // 模拟"导入前"的本机状态
    SharedPreferences.setMockInitialValues(<String, Object>{});
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  test('导入后 reload：收藏夹 / 主题 / 统计 / 考试日期 / 播放偏好 立即刷新', () async {
    // 触发 build（异步读盘）
    container.read(favoritesProvider);
    container.read(themeProvider);
    container.read(statsProvider);
    container.read(studySettingsProvider);
    container.read(settingsProvider);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(themeProvider).seedMode, SeedMode.system);
    expect(container.read(studySettingsProvider).examDate, isNull);

    // 模拟 importBackup 已经写好偏好
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      AppConstants.keyFavoriteFolders,
      '[{"id":"f1","name":"导入的夹","sentenceIds":[10],"createdAt":0}]',
    );
    await prefs.setBool(AppConstants.keyFavoritesMigrated, true);
    await prefs.setString(AppConstants.keyThemeSeedMode, SeedMode.preset.name);
    await prefs.setInt(AppConstants.keyThemeSeedValue, 0xFF000000);
    await prefs.setString(AppConstants.keyThemeMode, 'dark');
    await prefs.setString(AppConstants.keyExamDate, '2026-06-19');
    await prefs.setString(AppConstants.keyExportScope, 'en');
    await prefs.setString(AppConstants.keyPlayMode, PlayMode.pauseThenNext.name);
    await prefs.setDouble(AppConstants.keySpeed, 1.5);
    await prefs.setString(
      AppConstants.statsDayKey('2026-05-19'),
      '{"listeningSeconds":300,"launchCount":1,"sentenceCount":3,'
          '"hourlySeconds":{"9":300},"sentenceCounts":{"10":3}}',
    );

    // 与 data_backup_section._reloadAll() 完全一致的调用顺序
    await container.read(favoritesProvider.notifier).reloadFromPrefs();
    await container.read(themeProvider.notifier).reloadFromPrefs();
    await container.read(studySettingsProvider.notifier).reloadFromPrefs();
    await container.read(settingsProvider.notifier).reloadFromPrefs();
    await container.read(statsProvider.notifier).reloadFromPrefs();

    // 收藏夹
    final folders = container.read(favoritesProvider).folders;
    expect(folders, hasLength(1));
    expect(folders.single.name, '导入的夹');
    // 主题（含颜色，不只是模式）
    final theme = container.read(themeProvider);
    expect(theme.seedMode, SeedMode.preset);
    expect(theme.seedColor?.toARGB32(), 0xFF000000);
    expect(theme.mode, ThemeModePreference.dark);
    // 学习与考试
    final study = container.read(studySettingsProvider);
    expect(study.examDate, isNotNull);
    expect(study.exportScope.name, 'en');
    // 播放偏好
    final settings = container.read(settingsProvider);
    expect(settings.playMode, PlayMode.pauseThenNext);
    expect(settings.speed, 1.5);
    // 统计（日表已进内存，聚合结果可读）
    final stats = container.read(statsProvider);
    expect(stats.days.containsKey('2026-05-19'), isTrue);
  });

  test('已知遗留：sort_mode 不在 reload 范围内（下次启动生效）', () async {
    container.read(settingsProvider);
    await Future<void>.delayed(Duration.zero);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.keySortMode, 'level');
    await container.read(settingsProvider.notifier).reloadFromPrefs();

    // SettingsState 没有 sortMode 字段 —— 排序由 SentenceListNotifier 启动时读盘。
    // 这里把现状固化下来，避免有人误以为"导入后排序立即生效"。
    expect(prefs.getString(AppConstants.keySortMode), 'level');
    expect(
      container.read(settingsProvider).playMode,
      PlayMode.autoNext,
      reason: 'SettingsState 只覆盖 playMode/speed/delay，不含排序',
    );
  });
}
