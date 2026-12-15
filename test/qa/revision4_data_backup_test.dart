import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/services/data_backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 修订 4「用户数据导出 / 导入」验收（QA 独立验证）
///
/// 覆盖三件事：
/// 1. **完整往返**：收藏夹 / 统计日表 / 单句次数 / 考试日期 / 阶段区间 / 主题 /
///    导出范围 全部还原，且类型不漂移。
/// 2. **白名单**：条款、自动检查日期、手动检查时间戳必须留在本机。
/// 3. **坏文件零写入**：拒绝时不能留下半覆盖状态（用户数据不可撤销）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late DataBackupService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('icao_backup_qa');
    service = DataBackupService(resolveDirectory: () async => tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('导出 → 清空 → 导入：七类用户数据全部还原且类型不变', () async {
    const foldersJson =
        '[{"id":"default","name":"我的收藏","sentenceIds":[10,20],"createdAt":0},'
        '{"id":"f1","name":"难点句","sentenceIds":[30],"createdAt":1700000000000}]';
    const statsSentencesJson = '{"10":{"playCount":5,"listeningMs":120000}}';
    const dayKey = 'stats_day_2026-05-19';
    const dayJson = '{"listeningSeconds":120,"launchCount":1,'
        '"sentenceCount":2,"hourlySeconds":{"9":120},"sentenceCounts":{"10":2}}';

    SharedPreferences.setMockInitialValues(<String, Object>{
      // 1) 收藏夹（String JSON）
      AppConstants.keyFavoriteFolders: foldersJson,
      AppConstants.keyFavoritesMigrated: true, // bool
      // 2) 统计：每日前缀 + 单句累计
      dayKey: dayJson,
      AppConstants.keyStatsSentences: statsSentencesJson,
      // 3) 学习与考试（String 日期）
      AppConstants.keyExamDate: '2026-06-19',
      AppConstants.keyStageStart: '2026-05-01',
      AppConstants.keyStageEnd: '2026-07-30',
      AppConstants.keyExportScope: 'zh',
      // 4) 主题（String + int）
      AppConstants.keyThemeMode: 'dark',
      AppConstants.keyThemeSeedMode: 'preset',
      AppConstants.keyThemeSeedValue: 0xFF000000,
      // 5) 播放偏好（double / int / String）
      AppConstants.keyPlayMode: 'pauseThenNext',
      AppConstants.keySpeed: 1.2, // double
      AppConstants.keyPauseThenNextDelay: 8, // int
      AppConstants.keyLastPlayedIndex: 42, // int
      AppConstants.keySortMode: 'level',
      // 6) 公告已读（String JSON）
      AppConstants.keyReadAnnouncementIds: '[1,3]',
      // 7) 必须**不**迁移的本机状态
      AppConstants.keyTermsAccepted: true,
      AppConstants.keyLastAutoCheckDate: '2026-05-19',
      AppConstants.keyLastManualCheckTime: 1748000000000,
      AppConstants.keyOnboardingDone: true,
      AppConstants.keyStatsLastLaunchMs: 1748000000001,
    });

    final export = await service.exportBackup();
    expect(export.ok, isTrue, reason: export.error?.name);

    final doc =
        jsonDecode(await File(export.path!).readAsString()) as Map<String, dynamic>;
    expect(doc['schema'], 1);
    expect(doc['app'], 'icao_assistant');
    expect(doc['version'], '3.0.1R2');
    expect(doc['exportedAt'], isA<String>());
    final prefsPayload = doc['prefs'] as Map<String, dynamic>;

    // 白名单排除项：一个都不能出现在备份里
    for (final forbidden in <String>[
      AppConstants.keyTermsAccepted,
      AppConstants.keyLastAutoCheckDate,
      AppConstants.keyLastManualCheckTime,
      AppConstants.keyOnboardingDone,
      AppConstants.keyStatsLastLaunchMs,
    ]) {
      expect(
        prefsPayload.containsKey(forbidden),
        isFalse,
        reason: '$forbidden 属本机状态，不应被迁移',
      );
    }

    // 模拟换机：本机数据清空（含旧值，确保是"导入"而不是"没动"）
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyThemeMode: 'light',
    });

    final imported = await service.importBackup(export.path!);
    expect(imported.ok, isTrue, reason: imported.error?.name);
    expect(imported.skipped, 0, reason: '全部都是白名单内且类型正确');
    expect(imported.imported, prefsPayload.length);

    final prefs = await SharedPreferences.getInstance();
    // 1) 收藏夹
    expect(prefs.getString(AppConstants.keyFavoriteFolders), foldersJson);
    expect(prefs.getBool(AppConstants.keyFavoritesMigrated), isTrue);
    // 2) 统计
    expect(prefs.getString(dayKey), dayJson);
    expect(prefs.getString(AppConstants.keyStatsSentences), statsSentencesJson);
    // 3) 学习与考试
    expect(prefs.getString(AppConstants.keyExamDate), '2026-06-19');
    expect(prefs.getString(AppConstants.keyStageStart), '2026-05-01');
    expect(prefs.getString(AppConstants.keyStageEnd), '2026-07-30');
    expect(prefs.getString(AppConstants.keyExportScope), 'zh');
    // 4) 主题
    expect(prefs.getString(AppConstants.keyThemeMode), 'dark');
    expect(prefs.getString(AppConstants.keyThemeSeedMode), 'preset');
    expect(prefs.getInt(AppConstants.keyThemeSeedValue), 0xFF000000);
    // 5) 播放偏好：类型必须保真（getInt 拿到的不能是 String，反之亦然）
    expect(prefs.getString(AppConstants.keyPlayMode), 'pauseThenNext');
    expect(prefs.getDouble(AppConstants.keySpeed), 1.2);
    expect(prefs.getInt(AppConstants.keyPauseThenNextDelay), 8);
    expect(prefs.getInt(AppConstants.keyLastPlayedIndex), 42);
    expect(prefs.getString(AppConstants.keySortMode), 'level');
    // 6) 公告
    expect(prefs.getString(AppConstants.keyReadAnnouncementIds), '[1,3]');
    // 7) 本机状态：导入不得「顺手」写回
    expect(prefs.getBool(AppConstants.keyTermsAccepted), isNull);
    expect(prefs.getString(AppConstants.keyLastAutoCheckDate), isNull);
    expect(prefs.getInt(AppConstants.keyLastManualCheckTime), isNull);
    expect(prefs.getBool(AppConstants.keyOnboardingDone), isNull);
  });

  test('统计日表按 stats_day_ 前缀迁移，前缀本身不算 key', () {
    expect(DataBackupService.isWhitelisted('stats_day_2026-01-01'), isTrue);
    expect(DataBackupService.isWhitelisted('stats_day_'), isFalse);
    expect(DataBackupService.isWhitelisted('stats_day'), isFalse);
    expect(DataBackupService.isWhitelisted('stats_day_x'), isTrue);
    expect(DataBackupService.kindOf('stats_day_2026-01-01'), BackupValueKind.text);
    expect(DataBackupService.kindOf(AppConstants.keyTermsAccepted), isNull);
    expect(DataBackupService.kindOf(AppConstants.keyLastAutoCheckDate), isNull);
    expect(DataBackupService.kindOf(AppConstants.keyLastManualCheckTime), isNull);
  });

  test('坏文件（非 JSON / app 错 / schema 不支持 / prefs 非对象）零写入', () async {
    // 本机已有数据：拒绝导入后必须一字不改
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyThemeMode: 'light',
      AppConstants.keyFavoriteFolders: '[]',
    });
    final prefs = await SharedPreferences.getInstance();

    Future<void> expectRejected(String fileName, String content) async {
      final path = '${tempDir.path}${Platform.pathSeparator}$fileName';
      await File(path).writeAsString(content);
      final result = await service.importBackup(path);
      expect(result.ok, isFalse, reason: '$fileName 应被拒绝');
      expect(prefs.getString(AppConstants.keyThemeMode), 'light',
          reason: '$fileName 不得覆盖已有值');
      expect(prefs.getString(AppConstants.keyFavoriteFolders), '[]');
      expect(prefs.getString(AppConstants.keyPlayMode), isNull);
    }

    await expectRejected('broken.json', '{not json');
    await expectRejected(
      'wrong_app.json',
      jsonEncode(<String, Object>{
        'schema': 1,
        'app': 'other_app',
        'prefs': <String, Object>{AppConstants.keyPlayMode: 'pauseThenNext'},
      }),
    );
    await expectRejected(
      'wrong_schema.json',
      jsonEncode(<String, Object>{
        'schema': 2,
        'app': 'icao_assistant',
        'prefs': <String, Object>{AppConstants.keyPlayMode: 'pauseThenNext'},
      }),
    );
    await expectRejected(
      'schema_not_int.json',
      jsonEncode(<String, Object>{
        'schema': '1',
        'app': 'icao_assistant',
        'prefs': <String, Object>{AppConstants.keyPlayMode: 'pauseThenNext'},
      }),
    );
    await expectRejected(
      'prefs_not_map.json',
      jsonEncode(<String, Object>{
        'schema': 1,
        'app': 'icao_assistant',
        'prefs': <Object>[],
      }),
    );
    await expectRejected('json_array.json', jsonEncode(<Object>[1, 2, 3]));

    // 明确错误分类（用户可见文案来自 BackupError）
    final brokenPath = '${tempDir.path}${Platform.pathSeparator}broken2.json';
    await File(brokenPath).writeAsString('{oops');
    final broken = await service.importBackup(brokenPath);
    expect(broken.error, BackupError.badFile);
    expect(broken.error!.message, contains('损坏'));
  });

  test('文件不存在 / 目录不可读 → ioError，不抛异常', () async {
    final result = await service.importBackup(
      '${tempDir.path}${Platform.pathSeparator}not_exist.json',
    );
    expect(result.ok, isFalse);
    expect(result.error, BackupError.ioError);
  });

  test('speed 在 JSON 里被解析为 int 时按 num 兼容（不静默丢倍速）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final path = '${tempDir.path}${Platform.pathSeparator}int_speed.json';
    await File(path).writeAsString(jsonEncode(<String, Object>{
      'schema': 1,
      'app': 'icao_assistant',
      'prefs': <String, Object>{AppConstants.keySpeed: 2},
    }));

    final result = await service.importBackup(path);
    expect(result.ok, isTrue);
    expect(result.imported, 1, reason: '1.0 倍速被写成整数 1 时不应丢弃');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble(AppConstants.keySpeed), 2.0);
  });

  test('导出文件名精确到秒，可用于同一天多次备份', () {
    expect(
      service.buildFileName(DateTime(2026, 5, 19, 9, 8, 7)),
      '阿思ICAO助手_用户数据_20260519_090807.json',
    );
    expect(
      service.buildFileName(DateTime(2026, 5, 19, 9, 8, 8)),
      isNot(service.buildFileName(DateTime(2026, 5, 19, 9, 8, 7))),
    );
  });
}
