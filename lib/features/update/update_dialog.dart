import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/update_info.dart';
import '../../services/apk_installer.dart';

/// 解析实际下载地址：后端未开通 R2 时不会下发 download_url，只下发 pan_link。
/// 回落到 pan_link 可保证「自动更新」在只有网盘/直链时依然可用。
String resolveUpdateDownloadUrl(UpdateInfo info) =>
    info.downloadUrl.isNotEmpty ? info.downloadUrl : info.panLink;

/// 更新弹窗组件
///
/// 展示新版本信息，提供三种更新方式：
/// - 自动更新：OTA 下载 APK 并触发安装
/// - 手动更新：打开网盘链接
/// - 以后再说：关闭弹窗
class UpdateDialog extends ConsumerStatefulWidget {
  /// 更新信息
  final UpdateInfo updateInfo;

  /// 是否为自动检查（true 时弹窗不可点外部关闭）
  final bool isAutoCheck;

  /// 构造函数
  const UpdateDialog({
    super.key,
    required this.updateInfo,
    required this.isAutoCheck,
  });

  /// 显示更新弹窗
  ///
  /// [context] BuildContext
  /// [updateInfo] 更新信息
  /// [isAutoCheck] 是否为自动检查
  static Future<void> show(
    BuildContext context, {
    required UpdateInfo updateInfo,
    required bool isAutoCheck,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: !isAutoCheck,
      builder: (context) => UpdateDialog(
        updateInfo: updateInfo,
        isAutoCheck: isAutoCheck,
      ),
    );
  }

  @override
  ConsumerState<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<UpdateDialog> {
  /// 是否正在下载
  bool _downloading = false;

  /// 下载进度（0.0 ~ 1.0）
  double _progress = 0.0;

  /// 下载状态文字
  String _statusText = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final info = widget.updateInfo;

    return PopScope(
      canPop: !widget.isAutoCheck,
      child: AlertDialog(
        title: Text('发现新版本 v${info.version}'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 更新说明
              Text(
                '更新说明：',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: SingleChildScrollView(
                  child: Text(
                    info.updateNotes,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // 文件大小
              if (info.fileSize > 0)
                Text(
                  '安装包大小：${_formatFileSize(info.fileSize)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.outline,
                  ),
                ),
              // 下载进度条
              if (_downloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                ),
                const SizedBox(height: 8),
                Text(
                  _statusText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.outline,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
        actions: [
          // 以后再说
          TextButton(
            onPressed: _downloading ? null : () => Navigator.of(context).pop(),
            child: const Text('以后再说'),
          ),
          // 手动更新
          if (info.panLink.isNotEmpty)
            TextButton(
              onPressed: _downloading ? null : _handleManualUpdate,
              child: const Text('手动更新'),
            ),
          // 自动更新（Windows 上无 APK 安装能力，隐藏按钮，保留手动更新网盘链接）
          if (!Platform.isWindows)
            FilledButton(
              onPressed: _downloading ? null : _handleAutoUpdate,
              child: const Text('自动更新'),
            ),
        ],
      ),
    );
  }

  /// 处理自动更新（下载 APK 并安装）
  Future<void> _handleAutoUpdate() async {
    final url = resolveUpdateDownloadUrl(widget.updateInfo);
    if (url.isEmpty) {
      setState(() {
        _downloading = false;
        _statusText = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('暂无下载地址，请稍后再试'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    setState(() {
      _downloading = true;
      _statusText = '准备下载...';
      _progress = 0.0;
    });

    final success = await ApkInstaller.downloadAndInstall(
      url,
      ref: ref,
      onProgress: (received, total) {
        if (total > 0) {
          final progress = received / total;
          setState(() {
            _progress = progress;
            _statusText =
                '下载中... ${(progress * 100).toStringAsFixed(0)}%';
          });
        }
      },
    );

    if (!mounted) return;

    if (success) {
      setState(() {
        _statusText = '下载完成，正在安装...';
      });
      // 安装器已触发，关闭弹窗
      if (mounted) {
        Navigator.of(context).pop();
      }
    } else {
      setState(() {
        _downloading = false;
        _statusText = '';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('下载失败，请尝试手动更新'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  /// 处理手动更新（打开网盘链接）
  Future<void> _handleManualUpdate() async {
    final url = Uri.parse(widget.updateInfo.panLink);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('无法打开链接'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '未知';
    const units = ['B', 'KB', 'MB', 'GB'];
    var size = bytes.toDouble();
    var unitIndex = 0;
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex++;
    }
    return '${size.toStringAsFixed(1)} ${units[unitIndex]}';
  }
}
