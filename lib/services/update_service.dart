import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/network/api_client.dart';
import '../features/update/update_dialog.dart';
import '../providers/announcement_provider.dart';
import '../routing/app_router.dart';
import '../widgets/shared/announcement_dialog.dart';

/// 版本号工具类
///
/// 提供版本号比较功能，支持 major.minor.patch 格式。
class VersionUtils {
  VersionUtils._();

  /// 比较两个版本号
  ///
  /// [v1] 版本号 1（如 "1.0.0"、"3.0.1R2"）
  /// [v2] 版本号 2（如 "1.1.0"、"3.0.1R2"）
  ///
  /// 支持可选的修订后缀 `R2` / `-r2`（同一主版本内的修订版，`3.0.1R2 > 3.0.1`，
  /// `3.0.1R2 < 3.0.2`），并忽略 `+build` 构建号。
  ///
  /// Returns:
  /// - 负数：v1 < v2
  /// - 0：v1 == v2
  /// - 正数：v1 > v2
  static int compareVersions(String v1, String v2) {
    final parsed1 = _parseVersion(v1);
    final parsed2 = _parseVersion(v2);
    for (var i = 0; i < 3; i++) {
      if (parsed1.numbers[i] != parsed2.numbers[i]) {
        return parsed1.numbers[i].compareTo(parsed2.numbers[i]);
      }
    }
    return parsed1.revision.compareTo(parsed2.revision);
  }

  /// 解析版本号：`x.y.z` + 可选 `R<n>` / `-r<n>` 修订后缀，忽略 `+build`
  static ({List<int> numbers, int revision}) _parseVersion(String raw) {
    final clean = raw.split('+').first.trim();
    final match =
        RegExp(r'^(\d+(?:\.\d+)*)(?:[-_]?[Rr](\d+))?$').firstMatch(clean);
    if (match != null) {
      final numbers =
          match.group(1)!.split('.').map((part) => int.tryParse(part) ?? 0).toList();
      while (numbers.length < 3) {
        numbers.add(0);
      }
      final revision =
          match.group(2) == null ? 0 : int.tryParse(match.group(2)!) ?? 0;
      return (numbers: numbers.sublist(0, 3), revision: revision);
    }
    // 兜底：未知格式按旧的逐段解析逻辑（非数字段按 0 处理）
    final parts = clean.split('.');
    final numbers = <int>[];
    for (var i = 0; i < 3; i++) {
      numbers.add(i < parts.length ? int.tryParse(parts[i]) ?? 0 : 0);
    }
    return (numbers: numbers, revision: 0);
  }

  /// 判断是否需要更新
  ///
  /// [currentVersion] 当前版本号
  /// [latestVersion] 最新版本号
  ///
  /// Returns: true 如果 latestVersion > currentVersion
  static bool needsUpdate(String currentVersion, String latestVersion) {
    return compareVersions(currentVersion, latestVersion) < 0;
  }
}

/// 更新检查服务
///
/// 提供启动自动检查和手动检查更新功能，
/// 包含日期判断、冷却控制、版本比对逻辑。
class UpdateService {
  /// 启动时自动检查（更新 + 公告）
  ///
  /// [ref] WidgetRef 用于读取 Provider
  ///
  /// 流程：
  /// 1. 延迟 5 秒
  /// 2. 解析出有效的 Navigator context（GoRouter 的 root navigatorKey）
  /// 3. 检查今天是否已检查过（SharedPreferences 日期比对）
  /// 4. 检查更新 → 有新版本则弹出 UpdateDialog
  /// 5. 获取公告 → 逐条弹出未读 AnnouncementDialog
  /// 6. 仅在 API 请求成功时保存今天日期（避免网络失败时跳过次日检查）
  /// 7. 所有网络错误静默处理
  ///
  /// 注意：不再使用 App 根 context 弹窗。App 根 Widget 的 context 位于
  /// MaterialApp.router 之上，Navigator.of(context) 向上找不到 Navigator，
  /// 会导致 showDialog 抛未捕获异常、弹窗不显示且跳过保存日期。
  /// 改为从 GoRouter 的 root navigatorKey 取得位于 Navigator 子树内的 context。
  static Future<void> performStartupCheck(WidgetRef ref) async {
    // 延迟 5 秒
    await Future.delayed(
      Duration(seconds: AppConstants.startupCheckDelaySeconds),
    );

    // 解析出有效的 Navigator context：
    // App 根 context 在 MaterialApp.router 之上，Navigator.of 向上找不到
    // Navigator，会导致 showDialog 抛未捕获异常、弹窗不显示。
    // 改用 GoRouter 的 root navigatorKey 获取位于 Navigator 子树内的 context。
    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;

    final prefs = await SharedPreferences.getInstance();

    // 检查今天是否已检查过
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final lastCheckDate =
        prefs.getString(AppConstants.keyLastAutoCheckDate) ?? '';

    if (lastCheckDate == todayStr) {
      // 今天已检查过，跳过
      return;
    }

    final apiClient = ref.read(apiClientProvider);

    // 检查更新
    try {
      final updateInfo = await apiClient.getVersion();

      if (updateInfo != null && navContext.mounted) {
        // 获取当前版本号
        final packageInfo = await PackageInfo.fromPlatform();
        final currentVersion = packageInfo.version;

        // 比对版本号
        if (VersionUtils.needsUpdate(currentVersion, updateInfo.version) &&
            navContext.mounted) {
          await UpdateDialog.show(
            navContext,
            updateInfo: updateInfo,
            isAutoCheck: true,
          );
        }
      }
    } catch (_) {
      // 启动检查失败时静默处理
    }

    if (!navContext.mounted) return;

    // 检查公告
    try {
      final announcements = await apiClient.getAnnouncements();

      if (announcements.isEmpty || !navContext.mounted) return;

      // 获取已读公告 ID
      final announcementNotifier =
          ref.read(announcementProvider.notifier);
      final readIds = await announcementNotifier.getReadIds();

      // 过滤未读公告
      final unreadAnnouncements = announcements
          .where((a) => !readIds.contains(a.id))
          .toList();

      // 逐条弹出未读公告
      for (final announcement in unreadAnnouncements) {
        if (!navContext.mounted) break;
        await AnnouncementDialog.show(
          navContext,
          announcement: announcement,
          onRead: () {
            announcementNotifier.markAsRead(announcement.id);
          },
        );
      }
    } catch (_) {
      // 公告获取失败时静默处理
    }

    // 仅在 API 请求成功时保存今天日期，避免网络失败时跳过次日检查
    if (apiClient.lastRequestSucceeded) {
      await prefs.setString(AppConstants.keyLastAutoCheckDate, todayStr);
    }
  }

  /// 手动检查更新
  ///
  /// [context] BuildContext 用于显示弹窗和 SnackBar
  /// [ref] WidgetRef 用于读取 Provider
  ///
  /// 流程：
  /// 1. 检查冷却时间（120 秒）
  /// 2. 调用 API 获取最新版本
  /// 3. 版本比对
  /// 4. 有新版本 → 弹出 UpdateDialog
  /// 5. 已是最新 → SnackBar 提示
  static Future<void> manualCheckUpdate(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    // 检查冷却时间
    final lastCheckTime =
        prefs.getInt(AppConstants.keyLastManualCheckTime) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsed = now - lastCheckTime;

    if (elapsed <
        AppConstants.manualCheckCooldownSeconds * 1000) {
      // 冷却中
      final remaining = AppConstants.manualCheckCooldownSeconds -
          (elapsed ~/ 1000);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('请勿频繁检查，$remaining 秒后再试'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    // 保存当前时间戳
    await prefs.setInt(AppConstants.keyLastManualCheckTime, now);

    try {
      final apiClient = ref.read(apiClientProvider);
      final updateInfo = await apiClient.getVersion();

      if (!context.mounted) return;

      if (updateInfo == null) {
        // 无更新数据
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('暂无更新信息'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      // 获取当前版本号
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      // 版本比对
      if (VersionUtils.needsUpdate(currentVersion, updateInfo.version)) {
        // 有新版本
        if (context.mounted) {
          await UpdateDialog.show(
            context,
            updateInfo: updateInfo,
            isAutoCheck: false,
          );
        }
      } else {
        // 已是最新版本
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('已是最新版本 v$currentVersion'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      // 网络错误
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('检查更新失败：$e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}
