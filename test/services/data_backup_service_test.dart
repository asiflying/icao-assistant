import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/services/data_backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 用户数据备份 / 导入服务测试（v3.0.1 修订 4）
///
/// 覆盖：导出→导入往返、白名单边界（`terms_accepted` 绝不写入）、
/// 坏文件 / 错误 app / 错误 schema 的拒绝、类型不符跳过计数。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late DataBackupService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('icao_backup_test');
    // 注入临时目录：生产环境走 path_provider，测试里没有平台通道
    service = DataBackupService(resolveDirectory: () async => tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('导出 → 导入往返：白名单 key 原样还原，terms_accepted 不写入新机', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyThemeMode: 'dark',
      AppConstants.keyPlayMode: 'pauseThenNext',
      AppConstants.keySpeed: 1.5,
      AppConstants.keyPauseThenNextDelay: 8,
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"我的收藏","sentenceIds":[10,20],"createdAt":0}]',
      AppConstants.keyExamDate: '2026-06-19',
      AppConstants.keyThemeSeedMode: 'preset',
      AppConstants.keyThemeSeedValue: 0xFF000000,
      AppConstants.statsDayKey('2026-05-19'):
          '{"listeningSeconds":120,"launchCount":1,"sentenceCount":2,'
              '"hourlySeconds":{"9":120},"sentenceCounts":{"10":2}}',
      // 以下两项**不应**进入备份
      AppConstants.keyTermsAccepted: true,
      AppConstants.keyLastAutoCheckDate: '2026-05-19',
    });

    final export = await service.exportBackup();
    expect(export.ok, isTrue, reason: export.error?.name);
    final file = File(export.path!);
    expect(await file.exists(), isTrue, reason: '写盘后必须真实存在');

    final doc = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(doc['schema'], 1);
    expect(doc['app'], 'icao_assistant');
    expect(doc['version'], '3.0.1R2');
    expect(doc['exportedAt'], isA<String>());
    final prefsJson = doc['prefs'] as Map<String, dynamic>;
    expect(prefsJson.containsKey(AppConstants.keyTermsAccepted), isFalse);
    expect(prefsJson.containsKey(AppConstants.keyLastAutoCheckDate), isFalse);
    expect(prefsJson[AppConstants.keySpeed], 1.5);

    // 模拟"换了一台干净设备"
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final imported = await service.importBackup(export.path!);
    expect(imported.ok, isTrue, reason: imported.error?.name);
    expect(imported.imported, prefsJson.length);
    expect(imported.skipped, 0);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppConstants.keyThemeMode), 'dark');
    expect(prefs.getString(AppConstants.keyPlayMode), 'pauseThenNext');
    expect(prefs.getDouble(AppConstants.keySpeed), 1.5);
    expect(prefs.getInt(AppConstants.keyPauseThenNextDelay), 8);
    expect(prefs.getString(AppConstants.keyExamDate), '2026-06-19');
    expect(prefs.getInt(AppConstants.keyThemeSeedValue), 0xFF000000);
    expect(
      prefs.getString(AppConstants.statsDayKey('2026-05-19')),
      isNotNull,
      reason: '每日统计按前缀白名单迁移',
    );
    // 关键边界：条款接受状态必须留在本机
    expect(prefs.getBool(AppConstants.keyTermsAccepted), isNull);
    expect(prefs.getString(AppConstants.keyLastAutoCheckDate), isNull);
  });

  test('坏 JSON / 错误 app / 错误 schema 一律拒绝且不写任何 key', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    final brokenFile = File('${tempDir.path}${Platform.pathSeparator}broken.json');
    await brokenFile.writeAsString('{not json');
    final broken = await service.importBackup(brokenFile.path);
    expect(broken.ok, isFalse);
    expect(broken.error, BackupError.badFile);

    final wrongAppFile = File('${tempDir.path}${Platform.pathSeparator}app.json');
    await wrongAppFile.writeAsString(jsonEncode(<String, Object>{
      'schema': 1,
      'app': 'other_app',
      'prefs': <String, Object>{AppConstants.keyThemeMode: 'dark'},
    }));
    final wrongApp = await service.importBackup(wrongAppFile.path);
    expect(wrongApp.ok, isFalse);
    expect(wrongApp.error, BackupError.unsupported);

    final wrongSchemaFile =
        File('${tempDir.path}${Platform.pathSeparator}schema.json');
    await wrongSchemaFile.writeAsString(jsonEncode(<String, Object>{
      'schema': 99,
      'app': 'icao_assistant',
      'prefs': <String, Object>{AppConstants.keyThemeMode: 'dark'},
    }));
    final wrongSchema = await service.importBackup(wrongSchemaFile.path);
    expect(wrongSchema.ok, isFalse);
    expect(wrongSchema.error, BackupError.unsupported);

    expect(prefs.getString(AppConstants.keyThemeMode), isNull);
  });

  test('类型不符的 key 跳过并计数，合法 key 照常写入', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final path = '${tempDir.path}${Platform.pathSeparator}mixed.json';
    await File(path).writeAsString(jsonEncode(<String, Object>{
      'schema': 1,
      'app': 'icao_assistant',
      'version': '3.0.1',
      'prefs': <String, Object>{
        AppConstants.keyThemeMode: 'light', // 合法
        AppConstants.keySpeed: 'fast', // 类型不符（应为 num）
        AppConstants.keyPauseThenNextDelay: '8', // 类型不符（应为 int）
        AppConstants.keyTermsAccepted: true, // 非白名单
      },
    }));

    final result = await service.importBackup(path);
    expect(result.ok, isTrue);
    expect(result.imported, 1);
    expect(result.skipped, 3);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppConstants.keyThemeMode), 'light');
    expect(prefs.get(AppConstants.keySpeed), isNull);
    expect(prefs.getBool(AppConstants.keyTermsAccepted), isNull);
  });

  test('白名单边界：统计前缀生效，瞬态与条款 key 不在白名单', () {
    expect(DataBackupService.isWhitelisted(AppConstants.keyFavoriteFolders), isTrue);
    expect(DataBackupService.isWhitelisted('stats_day_2026-05-19'), isTrue);
    expect(DataBackupService.isWhitelisted(AppConstants.keyStatsDayPrefix), isFalse);
    expect(DataBackupService.isWhitelisted(AppConstants.keyTermsAccepted), isFalse);
    expect(DataBackupService.isWhitelisted(AppConstants.keyLastAutoCheckDate), isFalse);
    expect(DataBackupService.isWhitelisted(AppConstants.keyLastManualCheckTime), isFalse);
    expect(DataBackupService.isWhitelisted(AppConstants.keyOnboardingDone), isFalse);
  });

  test('导出文件名为 阿思ICAO助手_用户数据_yyyyMMdd_HHmmss.json', () {
    final name = service.buildFileName(DateTime(2026, 5, 19, 9, 8, 7));
    expect(name, '阿思ICAO助手_用户数据_20260519_090807.json');
  });
}
