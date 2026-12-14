import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/folders_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/study_settings_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/data_backup_service.dart';
import '../../../services/export_service.dart';
import '../../favorites/widgets/export_result_dialog.dart';
import 'appearance_section.dart';

/// 数据备份分组：导出 / 导入用户数据（换机迁移用）
///
/// 两个入口都**不带副标题**（用户明确要求精简）；
/// 导出成功后复用收藏夹导出的结果弹窗（含「复制路径 / 打开文件」），
/// 让两个导出入口的操作习惯一致。
class DataBackupSection extends ConsumerStatefulWidget {
  const DataBackupSection({super.key});

  @override
  ConsumerState<DataBackupSection> createState() => _DataBackupSectionState();
}

class _DataBackupSectionState extends ConsumerState<DataBackupSection> {
  /// 服务实例：目录走默认解析（与收藏夹导出同一目录）
  final DataBackupService _service = DataBackupService();

  /// 是否正在读写（防重复触发；导入是覆盖性操作，绝不能点两次）
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '数据备份'),
        ListTile(
          leading: const Icon(Icons.upload_file),
          title: const Text('导出用户数据'),
          enabled: !_busy,
          onTap: _busy ? null : _export,
        ),
        ListTile(
          leading: const Icon(Icons.download),
          title: const Text('导入用户数据'),
          enabled: !_busy,
          onTap: _busy ? null : _import,
        ),
      ],
    );
  }

  /// 导出：写 JSON 文件 → 用统一的导出结果弹窗展示路径
  Future<void> _export() async {
    setState(() => _busy = true);
    final result = await _service.exportBackup();
    if (!mounted) return;
    setState(() => _busy = false);

    if (!result.ok) {
      _toast(result.error?.message ?? BackupError.ioError.message);
      return;
    }
    final path = result.path ?? '';
    await ExportResultDialog.show(
      context,
      result: ExportResult.success(path),
      fileName: _fileNameOf(path),
    );
  }

  /// 导入：选文件 → 二次确认 → 写入偏好 → 刷新各 Notifier
  Future<void> _import() async {
    final String? path;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['json'],
        // 只要路径：备份文件很小但没必要一次性读进内存两份
        withData: false,
      );
      path = picked?.files.single.path;
    } catch (error) {
      _toast('无法打开文件选择器，请检查系统权限');
      debugPrint('[备份] 文件选择失败：$error');
      return;
    }
    // 用户取消选择
    if (path == null || path.isEmpty) return;
    if (!mounted) return;

    final confirmed = await _confirmOverwrite();
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final result = await _service.importBackup(path);
    if (!mounted) return;

    if (!result.ok) {
      setState(() => _busy = false);
      await _showImportFailure(result.error ?? BackupError.badFile);
      return;
    }

    // 导入成功后立刻刷新受影响的 Notifier（收藏夹 / 主题 / 统计 / 考试日期
    // 必须即时生效，不要求用户重启）
    await _reloadAll();
    if (!mounted) return;
    setState(() => _busy = false);

    final skippedText =
        result.skipped > 0 ? '，跳过 ${result.skipped} 项无效数据' : '';
    _toast('已导入 ${result.imported} 项$skippedText');
  }

  /// 覆盖式导入的二次确认（主按钮用 error 色，明确"危险操作"）
  Future<bool?> _confirmOverwrite() {
    final colorScheme = Theme.of(context).colorScheme;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入用户数据'),
        content: const Text(
          '将用所选备份文件覆盖本机的收藏夹、学习统计与偏好设置。'
          '此操作不可撤销（使用条款需在本机重新确认，不受备份影响）。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('覆盖导入'),
          ),
        ],
      ),
    );
  }

  /// 导入失败弹窗（可读文案，不用 SnackBar 以免用户看不到原因）
  Future<void> _showImportFailure(BackupError error) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入失败'),
        content: Text(error.message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  /// 让内存状态跟上刚落盘的数据
  ///
  /// 顺序无关，但必须全部 await：Setting 页在导入完成前保持 busy，
  /// 避免用户看到"导入完成"却还是旧数据。
  Future<void> _reloadAll() async {
    await ref.read(favoritesProvider.notifier).reloadFromPrefs();
    await ref.read(themeProvider.notifier).reloadFromPrefs();
    await ref.read(studySettingsProvider.notifier).reloadFromPrefs();
    await ref.read(settingsProvider.notifier).reloadFromPrefs();
    await ref.read(statsProvider.notifier).reloadFromPrefs();
  }

  /// 从完整路径取文件名（仅展示用）
  String _fileNameOf(String path) {
    if (path.isEmpty) return '';
    final parts = path.split(Platform.pathSeparator);
    return parts.isEmpty ? path : parts.last;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1800),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
