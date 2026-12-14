import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../core/utils/date_util.dart';
import '../data/models/favorite_folder.dart';
import '../data/models/sentence_model.dart';
import '../data/models/study_settings.dart';
import 'docx_builder.dart';

/// 导出失败原因（PRD §8：四分类 + 空夹拦截）
enum ExportError {
  /// 存储空间不足
  noSpace,

  /// 没有写入权限
  noPermission,

  /// 文件被其他程序占用
  busy,

  /// 收藏夹为空
  emptyFolder,

  /// 未知错误
  unknown;

  /// 用户可见文案
  String get message {
    switch (this) {
      case ExportError.noSpace:
        return '存储空间不足，请清理后重试';
      case ExportError.noPermission:
        return '没有写入权限，请检查系统设置';
      case ExportError.busy:
        return '文件被其他程序占用，请关闭后重试';
      case ExportError.emptyFolder:
        return '收藏夹为空，无法导出';
      case ExportError.unknown:
        return '未知错误，可复制错误信息反馈给我们';
    }
  }
}

/// 导出结果（不可变）
class ExportResult {
  /// 是否成功
  final bool ok;

  /// 成功时的完整文件路径
  final String? path;

  /// 因句子已下架而被跳过的条数
  final int skippedCount;

  /// 失败原因
  final ExportError? error;

  const ExportResult({
    required this.ok,
    this.path,
    this.skippedCount = 0,
    this.error,
  });

  factory ExportResult.success(String path, {int skippedCount = 0}) =>
      ExportResult(ok: true, path: path, skippedCount: skippedCount);

  factory ExportResult.failure(ExportError error, {int skippedCount = 0}) =>
      ExportResult(ok: false, error: error, skippedCount: skippedCount);
}

/// 收藏夹导出服务
///
/// 职责：目录解析（平台差异）、文件名去重、写盘、错误分类、打开文件。
/// 纯本地：不联网、不上传、不申请额外存储权限。
class ExportService {
  const ExportService();

  /// 文件名非法字符（Windows 与多数文件管理器一致）
  static const List<String> _illegalChars = <String>[
    '\\',
    '/',
    ':',
    '*',
    '?',
    '"',
    '<',
    '>',
    '|',
  ];

  /// 导出目录
  ///
  /// - Android / iOS：应用私有文档目录 `/导出/`（靠 `open_filex` 的
  ///   FileProvider 打开，避免申请存储权限）
  /// - Windows / 其他桌面：「文档/ICAO助手/导出/」，用户可直接在资源管理器打开
  Future<Directory> resolveDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final segments = <String>[base.path];
    if (!Platform.isAndroid && !Platform.isIOS) {
      // 桌面端放在「文档/ICAO助手/」，用户可自行在资源管理器中浏览
      segments.add('ICAO助手');
    }
    segments.add('导出');
    return Directory(segments.join(Platform.pathSeparator));
  }

  /// 生成不冲突的文件名：`{夹名}_{yyyyMMdd}.docx`，同名追加 `(2)`
  ///
  /// [taken] 为目录内**已存在文件名的小写集合**（Windows 文件名不区分大小写）。
  String buildFileName(String folderName, DateTime day, Set<String> taken) {
    final base = '${_sanitizeFileName(folderName)}_${DateUtil.formatCompact(day)}';
    var candidate = '$base.docx';
    var index = 2;
    while (taken.contains(candidate.toLowerCase())) {
      candidate = '$base($index).docx';
      index++;
    }
    return candidate;
  }

  /// 错误分类：按 errno 映射到用户可理解的四种原因
  ExportError classifyError(Object error) {
    if (error is FileSystemException) {
      final code = error.osError?.errorCode;
      switch (code) {
        case 28: // ENOSPC (Linux / Android)
        case 112: // ERROR_DISK_FULL (Windows)
          return ExportError.noSpace;
        case 13: // EACCES
        case 5: // ERROR_ACCESS_DENIED (Windows)
        case 1: // ERROR_ACCESS_DENIED 变体
          return ExportError.noPermission;
        case 26: // ETXTBSY
        case 32: // EBUSY
          return ExportError.busy;
        default:
          return ExportError.unknown;
      }
    }
    return ExportError.unknown;
  }

  /// 导出收藏夹为 .docx
  ///
  /// [allSentences] 为全量句子（用于按 `sentenceIds` 映射并统计失效条目）。
  Future<ExportResult> exportFolder(
    FavoriteFolder folder,
    List<Sentence> allSentences,
    ExportScope scope,
  ) async {
    if (folder.sentenceIds.isEmpty) {
      return ExportResult.failure(ExportError.emptyFolder);
    }

    final byOrder = <int, Sentence>{
      for (final sentence in allSentences) sentence.blueBookOrder: sentence,
    };
    final ordered = <Sentence>[];
    var skipped = 0;
    for (final order in folder.sentenceIds) {
      final sentence = byOrder[order];
      if (sentence == null) {
        // 句子已下架：保留 ID 但导出时跳过并计数（PRD §7.2）
        skipped++;
      } else {
        ordered.add(sentence);
      }
    }
    if (ordered.isEmpty) {
      return ExportResult.failure(ExportError.emptyFolder, skippedCount: skipped);
    }

    final generatedAt = DateTime.now();
    try {
      final bytes = DocxBuilder.build(
        folder: folder,
        sentences: ordered,
        scope: scope,
        generatedAt: generatedAt,
      );
      final directory = await resolveDirectory();
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }

      final taken = <String>{};
      await for (final entity in directory.list()) {
        if (entity is File) {
          taken.add(entity.uri.pathSegments.last.toLowerCase());
        }
      }

      final fileName = buildFileName(folder.name, generatedAt, taken);
      final file = File('${directory.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(bytes, flush: true);

      // 写完自检：路径真实存在才向用户报成功（§10 易错点 3）
      if (!await file.exists()) {
        debugPrint('[导出] 写盘后自检失败：${file.path}');
        return ExportResult.failure(ExportError.unknown, skippedCount: skipped);
      }
      debugPrint('[导出] 成功：${file.path}（跳过 $skipped 条失效内容）');
      return ExportResult.success(file.path, skippedCount: skipped);
    } catch (error) {
      final classified = classifyError(error);
      debugPrint('[导出] 失败（${classified.name}）：$error');
      return ExportResult.failure(classified, skippedCount: skipped);
    }
  }

  /// 用系统默认程序打开文件；失败返回 false（UI 仅保留路径 + 复制）
  Future<bool> openFile(String path) async {
    try {
      final result = await OpenFilex.open(path);
      return result.type == ResultType.done;
    } catch (error) {
      debugPrint('[导出] 打开文件失败：$error');
      return false;
    }
  }

  /// 清洗文件名（非法字符替换为下划线，复用收藏夹名称的长度上限）
  String _sanitizeFileName(String raw) {
    var name = FavoriteFolder.sanitize(raw);
    for (final char in _illegalChars) {
      name = name.replaceAll(char, '_');
    }
    return name;
  }
}
