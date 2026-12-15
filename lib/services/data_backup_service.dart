import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_util.dart';
import 'export_service.dart';

/// 用户数据备份 / 迁移服务（R-v3.0.1-4）
///
/// 设计要点：
/// - **白名单**决定能带走的偏好：只迁移「用户创建的数据 + 用户偏好」，
///   条款接受状态（`terms_accepted`）**不迁移** —— 换机/重装后必须重新同意条款，
///   否则等于用一份文件绕过合规确认。
/// - **瞬态 key 不带**（自动检查日期、手动检查时间戳、进入次数去重时间戳）：
///   这些是设备相关的时间戳，迁移过去只会让新机在错误的时间判定冷却。
/// - 值保留原始类型（String / bool / int / double / List<String>），
///   不做 JSON 字符串化，导入时按白名单声明的类型校验，类型不符就跳过并计数。
/// - 文件名带秒级时间戳，导出到与收藏夹导出同一个目录（用户不必找两处）。
class DataBackupService {
  /// 备份文件 schema 版本（结构变更时 +1，导入端按此拒绝未知结构）
  static const int schemaVersion = 1;

  /// 备份文件标识（防止把其他 App 的 JSON 误当成本应用备份）
  static const String appTag = 'icao_assistant';

  /// 写入备份文件的版本号（与 `pubspec.yaml` 的 `3.0.1-r2+11` 主版本保持一致）
  static const String appVersion = '3.0.1R2';

  /// 目录解析器（测试注入临时目录；生产走 [ExportService.resolveDirectory]）
  final Future<Directory> Function() _resolveDirectory;

  DataBackupService({Future<Directory> Function()? resolveDirectory})
      : _resolveDirectory =
            resolveDirectory ?? const ExportService().resolveDirectory;

  /// 白名单 key → 期望值类型
  ///
  /// 显式声明类型而不是「读到什么类型就写什么类型」：导入端要能识别
  /// 「文件被手改过 / 版本不兼容」导致的类型漂移，跳过而不是把脏值写进偏好，
  /// 避免后续 `getInt` 抛 `TypeError` 让设置页整块崩掉。
  static const Map<String, BackupValueKind> whitelist =
      <String, BackupValueKind>{
    // ===== 播放与列表偏好 =====
    AppConstants.keyThemeMode: BackupValueKind.text,
    AppConstants.keyPlayMode: BackupValueKind.text,
    AppConstants.keySpeed: BackupValueKind.decimal,
    AppConstants.keyPauseThenNextDelay: BackupValueKind.integer,
    AppConstants.keyLastPlayedIndex: BackupValueKind.integer,
    AppConstants.keySortMode: BackupValueKind.text,
    AppConstants.keyFavoritesSortMode: BackupValueKind.text,
    // ===== 收藏夹 =====
    AppConstants.keyFavoriteFolders: BackupValueKind.text,
    AppConstants.keyFavoritesMigrated: BackupValueKind.flag,
    // ===== 学习统计 =====
    AppConstants.keyStatsSentences: BackupValueKind.text,
    // ===== 学习与考试 =====
    AppConstants.keyExamDate: BackupValueKind.text,
    AppConstants.keyStageStart: BackupValueKind.text,
    AppConstants.keyStageEnd: BackupValueKind.text,
    AppConstants.keyExportScope: BackupValueKind.text,
    // ===== 主题色 =====
    AppConstants.keyThemeSeedMode: BackupValueKind.text,
    AppConstants.keyThemeSeedValue: BackupValueKind.integer,
    // ===== 公告已读（迁移后不再重复弹已读公告）=====
    AppConstants.keyReadAnnouncementIds: BackupValueKind.text,
  };

  /// 每日统计按前缀匹配（`stats_day_yyyy-MM-dd`），逐日一个 key
  static const String _statsDayPrefix = AppConstants.keyStatsDayPrefix;

  /// 是否为白名单 key（精确匹配 或 每日统计前缀）
  static bool isWhitelisted(String key) {
    if (whitelist.containsKey(key)) return true;
    return key.startsWith(_statsDayPrefix) &&
        key.length > _statsDayPrefix.length;
  }

  /// 取 key 的期望类型（每日统计一律 String；非白名单返回 null）
  static BackupValueKind? kindOf(String key) {
    final exact = whitelist[key];
    if (exact != null) return exact;
    if (key.startsWith(_statsDayPrefix) && key.length > _statsDayPrefix.length) {
      return BackupValueKind.text;
    }
    return null;
  }

  /// 导出用户数据为 JSON 文件
  ///
  /// 返回成功路径 / 失败原因；不抛异常（调用方直接展示文案）。
  Future<BackupResult> exportBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = <String, Object>{};

    for (final key in prefs.getKeys()) {
      if (!isWhitelisted(key)) continue;
      final value = prefs.get(key);
      final encoded = _encodeValue(value);
      if (encoded == null) continue;
      payload[key] = encoded;
    }

    final exportedAt = DateTime.now();
    final document = <String, Object>{
      'schema': schemaVersion,
      'app': appTag,
      'version': appVersion,
      // ISO8601 便于用户肉眼核对「这份备份是什么时候的」
      'exportedAt': exportedAt.toIso8601String(),
      'prefs': payload,
    };

    try {
      final directory = await _resolveDirectory();
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      final file = File(
        '${directory.path}${Platform.pathSeparator}'
        '${buildFileName(exportedAt)}',
      );
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(document),
        flush: true,
      );
      // 写后自检：路径真实存在才报成功（与收藏夹导出同一口径）
      if (!await file.exists()) {
        debugPrint('[备份] 写盘后自检失败：${file.path}');
        return BackupResult.failure(BackupError.ioError);
      }
      debugPrint('[备份] 导出成功：${file.path}（${payload.length} 项）');
      return BackupResult.success(file.path);
    } catch (error) {
      debugPrint('[备份] 导出失败：$error');
      return BackupResult.failure(BackupError.ioError);
    }
  }

  /// 从备份文件导入（覆盖同 key 的本机值）
  ///
  /// 只写白名单内的 key；文件结构不认识时直接拒绝，绝不「部分写入后才发现错」。
  Future<ImportResult> importBackup(String path) async {
    final String raw;
    try {
      final file = File(path);
      if (!await file.exists()) {
        return ImportResult.failure(BackupError.ioError);
      }
      raw = await file.readAsString();
    } catch (error) {
      debugPrint('[备份] 读取失败：$error');
      return ImportResult.failure(BackupError.ioError);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (error) {
      debugPrint('[备份] JSON 解析失败：$error');
      return ImportResult.failure(BackupError.badFile);
    }
    if (decoded is! Map) return ImportResult.failure(BackupError.badFile);

    final schema = decoded['schema'];
    final app = decoded['app'];
    if (app != appTag) {
      debugPrint('[备份] 不是本应用的备份文件：app=$app');
      return ImportResult.failure(BackupError.unsupported);
    }
    if (schema is! int || schema != schemaVersion) {
      debugPrint('[备份] 不支持的备份结构：schema=$schema');
      return ImportResult.failure(BackupError.unsupported);
    }

    final prefsMap = decoded['prefs'];
    if (prefsMap is! Map) return ImportResult.failure(BackupError.badFile);

    final prefs = await SharedPreferences.getInstance();
    var imported = 0;
    var skipped = 0;

    for (final entry in prefsMap.entries) {
      final key = '${entry.key}';
      final kind = kindOf(key);
      // 非白名单（含 terms_accepted 等）：一律不写，也不计入 imported
      if (kind == null) {
        skipped++;
        continue;
      }
      if (!await _write(prefs, key, kind, entry.value)) {
        debugPrint('[备份] 跳过类型不符的项：$key = ${entry.value.runtimeType}');
        skipped++;
        continue;
      }
      imported++;
    }

    debugPrint('[备份] 导入完成：$imported 项，跳过 $skipped 项');
    return ImportResult.success(imported: imported, skipped: skipped);
  }

  /// 按期望类型写入单个 key；类型不符返回 false（不写入）
  Future<bool> _write(
    SharedPreferences prefs,
    String key,
    BackupValueKind kind,
    Object? value,
  ) async {
    switch (kind) {
      case BackupValueKind.text:
        if (value is! String) return false;
        await prefs.setString(key, value);
        return true;
      case BackupValueKind.flag:
        if (value is! bool) return false;
        await prefs.setBool(key, value);
        return true;
      case BackupValueKind.integer:
        if (value is! int) return false;
        await prefs.setInt(key, value);
        return true;
      case BackupValueKind.decimal:
        // JSON 里 `1` 会被解析成 int，对倍速这类 double 字段做 num 兼容
        if (value is! num) return false;
        await prefs.setDouble(key, value.toDouble());
        return true;
      case BackupValueKind.textList:
        if (value is! List) return false;
        final items = <String>[];
        for (final item in value) {
          if (item is! String) return false;
          items.add(item);
        }
        await prefs.setStringList(key, items);
        return true;
    }
  }

  /// 值序列化：保持原始类型，无法识别的类型返回 null（调用方跳过）
  Object? _encodeValue(Object? value) {
    if (value is String || value is bool || value is int || value is double) {
      return value;
    }
    if (value is List) {
      // SharedPreferences 只会有 List<String>，其余列表类型视为不可迁移
      final items = <String>[];
      for (final item in value) {
        if (item is! String) return null;
        items.add(item);
      }
      return items;
    }
    return null;
  }

  /// 备份文件名：`阿思ICAO助手_用户数据_yyyyMMdd_HHmmss.json`
  ///
  /// 精确到秒而不是天：同一天多次导出（比如迁移前后各导一次）不会互相覆盖，
  /// 也就不会出现「重试被跳过」之外的第二次失败。
  String buildFileName(DateTime at) {
    final stamp = '${DateUtil.formatCompact(at)}_'
        '${at.hour.toString().padLeft(2, '0')}'
        '${at.minute.toString().padLeft(2, '0')}'
        '${at.second.toString().padLeft(2, '0')}';
    return '阿思ICAO助手_用户数据_$stamp.json';
  }
}

/// 备份值类型（用于导入端校验，见 [DataBackupService.whitelist]）
enum BackupValueKind {
  /// String
  text,

  /// bool
  flag,

  /// int
  integer,

  /// double（JSON 中可能是 int，按 num 兼容）
  decimal,

  /// List<String>
  textList,
}

/// 导出失败 / 导入失败原因
enum BackupError {
  /// 文件读写失败（权限、空间、目录不可写）
  ioError,

  /// 文件不是合法 JSON 或缺少必要字段
  badFile,

  /// 是本应用的备份，但 schema 或 app 标识不认识（版本不兼容）
  unsupported;

  /// 用户可见文案
  String get message {
    switch (this) {
      case BackupError.ioError:
        return '文件读写失败，请检查存储权限与剩余空间后重试';
      case BackupError.badFile:
        return '备份文件已损坏或不是有效的 JSON 文件';
      case BackupError.unsupported:
        return '无法识别该备份文件，请确认是本应用导出的用户数据';
    }
  }
}

/// 导出结果
class BackupResult {
  /// 是否成功
  final bool ok;

  /// 成功时的完整路径
  final String? path;

  /// 失败原因
  final BackupError? error;

  const BackupResult({required this.ok, this.path, this.error});

  factory BackupResult.success(String path) =>
      BackupResult(ok: true, path: path);

  factory BackupResult.failure(BackupError error) =>
      BackupResult(ok: false, error: error);
}

/// 导入结果
class ImportResult {
  /// 成功写入的 key 数
  final int imported;

  /// 被跳过的 key 数（不在白名单 / 类型不符）
  final int skipped;

  /// 失败原因（成功时为 null）
  final BackupError? error;

  const ImportResult({
    this.imported = 0,
    this.skipped = 0,
    this.error,
  });

  /// 是否成功
  bool get ok => error == null;

  factory ImportResult.success({required int imported, required int skipped}) =>
      ImportResult(imported: imported, skipped: skipped);

  factory ImportResult.failure(BackupError error) => ImportResult(error: error);
}
