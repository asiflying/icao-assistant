import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../core/network/api_client.dart';

/// APK 下载与安装服务
///
/// 提供 APK 文件下载（带进度回调）和触发系统安装器功能。
class ApkInstaller {
  /// 下载 APK 并触发安装
  ///
  /// [downloadUrl] APK 下载 URL（相对路径或完整 URL）
  /// [onProgress] 下载进度回调，参数为 (已接收字节, 总字节)
  ///
  /// Returns:
  /// - true 如果成功触发安装器
  /// - false 如果下载或安装失败
  static Future<bool> downloadAndInstall(
    String downloadUrl, {
    void Function(int received, int total)? onProgress,
    WidgetRef? ref,
  }) async {
    // Windows 不支持 APK 安装（无 Android 包管理器），直接返回，
    // 避免调用 getExternalStorageDirectory() 在 Windows 上返回 null 导致崩溃。
    if (Platform.isWindows) return false;
    try {
      // 获取应用文档目录作为临时下载路径
      final dir = await getExternalStorageDirectory();
      if (dir == null) return false;

      // 构建保存路径
      final fileName = downloadUrl.split('/').last;
      final savePath = '${dir.path}/$fileName';

      // 检查文件是否已存在，存在则先删除
      final file = File(savePath);
      if (await file.exists()) {
        await file.delete();
      }

      // 下载 APK 文件
      final apiClient = ref?.read(apiClientProvider) ?? ApiClient();
      await apiClient.downloadApk(
        downloadUrl,
        savePath,
        onProgress: onProgress,
      );

      // 触发系统安装器
      final result = await OpenFilex.open(savePath);
      return result.type == ResultType.done;
    } catch (e) {
      return false;
    }
  }
}
