import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/favorite_folder.dart';
import '../../../providers/sentence_list_provider.dart';
import '../../../providers/study_settings_provider.dart';
import '../../../services/export_service.dart';

/// 导出动作编排（列表页与详情页共用一份实现）
///
/// 负责：取全量句子与导出范围 → 调 [ExportService] → 弹结果对话框（含重试）。
class FolderExporter {
  FolderExporter._();

  /// 导出并反馈结果
  ///
  /// [onBusy] 用于让调用方在导出期间把按钮切成加载态（防重复触发）。
  static Future<void> export(
    BuildContext context,
    WidgetRef ref,
    FavoriteFolder folder, {
    void Function(bool busy)? onBusy,
  }) async {
    onBusy?.call(true);
    ExportResult result;
    try {
      final sentences = ref.read(sentenceListProvider).sentences;
      final scope = ref.read(studySettingsProvider).exportScope;
      result = await const ExportService().exportFolder(folder, sentences, scope);
    } finally {
      onBusy?.call(false);
    }
    if (!context.mounted) return;

    await ExportResultDialog.show(
      context,
      result: result,
      fileName: fileNameOf(result.path),
      onRetry: () => export(context, ref, folder, onBusy: onBusy),
    );
  }

  /// 从完整路径取文件名（仅用于展示）
  static String fileNameOf(String? path) {
    if (path == null || path.isEmpty) return '';
    final parts = path.split(Platform.pathSeparator);
    return parts.isEmpty ? path : parts.last;
  }
}

/// 导出结果对话框
///
/// 成功：展示文件名 + 完整路径，并提供「复制路径」与「打开文件」两个动作
/// （主理人拍板：导出后必须能直接打开）；
/// 失败：展示四分类原因文案并提供「重试」。
class ExportResultDialog extends StatelessWidget {
  /// 导出结果
  final ExportResult result;

  /// 展示用文件名
  final String fileName;

  /// 失败时的重试回调
  final VoidCallback? onRetry;

  const ExportResultDialog({
    super.key,
    required this.result,
    required this.fileName,
    this.onRetry,
  });

  /// 显示对话框
  static Future<void> show(
    BuildContext context, {
    required ExportResult result,
    required String fileName,
    VoidCallback? onRetry,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => ExportResultDialog(
        result: result,
        fileName: fileName,
        onRetry: onRetry,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return result.ok ? _buildSuccess(context) : _buildFailure(context);
  }

  Widget _buildSuccess(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final path = result.path ?? '';

    return AlertDialog(
      title: const Text('已导出'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('文件：$fileName'),
          const SizedBox(height: 8),
          Text(
            '位置：',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          // 路径可能很长，允许换行并支持选中复制
          SelectableText(
            path,
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          ),
          if (result.skippedCount > 0) ...[
            const SizedBox(height: 12),
            Text(
              '已跳过 ${result.skippedCount} 条失效内容',
              style: TextStyle(color: colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _copyPath(context, path),
          child: const Text('复制路径'),
        ),
        TextButton(
          onPressed: () => _openFile(context, path),
          child: const Text('打开文件'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('知道了'),
        ),
      ],
    );
  }

  Widget _buildFailure(BuildContext context) {
    final error = result.error ?? ExportError.unknown;

    return AlertDialog(
      title: const Text('导出失败'),
      content: Text(error.message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        if (onRetry != null)
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              onRetry!();
            },
            child: const Text('重试'),
          ),
      ],
    );
  }

  /// 复制完整路径（Android 为应用私有目录，用户无法直接用文件管理器浏览）
  Future<void> _copyPath(BuildContext context, String path) async {
    if (path.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: path));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('路径已复制'),
          duration: Duration(milliseconds: 1200),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// 用系统默认程序打开文件；失败仅提示（文件仍在）
  Future<void> _openFile(BuildContext context, String path) async {
    if (path.isEmpty) return;
    final opened = await const ExportService().openFile(path);
    if (!context.mounted || opened) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('无法打开文件，可复制路径后手动打开'),
          duration: Duration(milliseconds: 1600),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
