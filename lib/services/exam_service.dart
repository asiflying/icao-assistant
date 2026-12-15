import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/network/api_client.dart';
import '../core/utils/date_util.dart';
import '../data/models/exam_blessing.dart';
import '../features/exam/exam_blessing_dialog.dart';
import '../routing/app_router.dart';

/// 考试相关客户端服务
///
/// 1. **考前一日祝福**：用户设置的考试日期为明天时，当天第一次打开软件弹出祝福；
///    祝福语从后台 `/api/exam/blessings` 获取并随机抽取一条，离线/为空时使用
///    [fallbackBlessing] 兜底。当天只弹一次（`exam_blessing_shown_date`）。
/// 2. **考试日期每日上报**：把用户设置的考试日期连同匿名设备标识每日上报一次
///    （`/api/exam/report`），供后台按日统计考试日期分布；同一天改期会立即重新上报。
class ExamService {
  ExamService._();

  /// 后台不可用或未配置祝福语时的默认祝福
  static const String fallbackBlessing = '阿思也会飞祝您本次考试顺利！';

  /// 是否正在展示祝福弹窗（防止启动与回前台重复触发）
  static bool _showingBlessing = false;

  /// 是否正在上报（防止并发重复请求）
  static bool _reporting = false;

  /// 是否应展示考前祝福
  ///
  /// 条件：已设置考试日期；考试日期正好是「今天 + 1 天」；今天尚未弹过。
  static bool shouldShowEveBlessing({
    required DateTime? examDate,
    required DateTime today,
    String? lastShownDate,
  }) {
    if (examDate == null) return false;
    final todayDay = DateUtil.dateOnly(today);
    if (DateUtil.dayDiff(examDate, todayDay) != 1) return false;
    return lastShownDate != DateUtil.formatDate(todayDay);
  }

  /// 从祝福语列表中随机抽取一条；列表为空/全为空白时返回 [fallbackBlessing]
  static String pickBlessing(List<ExamBlessing> blessings, Random random) {
    final contents = blessings
        .map((b) => b.content.trim())
        .where((content) => content.isNotEmpty)
        .toList();
    if (contents.isEmpty) return fallbackBlessing;
    return contents[random.nextInt(contents.length)];
  }

  /// 是否需要上报今天的考试日期（每日一次；当天改期也上报）
  static bool shouldReportExam({
    required String? examDate,
    required String today,
    String? lastReportDate,
    String? lastReportExamDate,
  }) {
    if (examDate == null || examDate.isEmpty) return false;
    return !(lastReportDate == today && lastReportExamDate == examDate);
  }

  /// 获取（或首次生成）匿名设备标识
  ///
  /// 16 字节随机十六进制串，不含任何设备信息/个人信息，仅用于按天去重统计。
  static Future<String> ensureDeviceId(SharedPreferences prefs) async {
    final existing = prefs.getString(AppConstants.keyDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;

    final random = Random.secure();
    final buffer = StringBuffer('dev_');
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    final id = buffer.toString();
    await prefs.setString(AppConstants.keyDeviceId, id);
    return id;
  }

  /// 上报当前设置的考试日期（每日一次，失败下次启动重试）
  ///
  /// 注意：进入本方法后只同步读取一次 `ref`，之后不再持有 ref。
  static Future<void> syncReport(WidgetRef ref, {DateTime? now}) async {
    if (_reporting) return;
    final client = ref.read(apiClientProvider);
    _reporting = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final examDate = prefs.getString(AppConstants.keyExamDate);
      final today = DateUtil.formatDate(DateUtil.dateOnly(now ?? DateTime.now()));
      if (!shouldReportExam(
        examDate: examDate,
        today: today,
        lastReportDate: prefs.getString(AppConstants.keyExamReportDate),
        lastReportExamDate: prefs.getString(AppConstants.keyExamReportExamDate),
      )) {
        return;
      }

      final deviceId = await ensureDeviceId(prefs);
      final success = await client.reportExamDate(
        deviceId: deviceId,
        examDate: examDate!,
      );
      if (success) {
        await prefs.setString(AppConstants.keyExamReportDate, today);
        await prefs.setString(AppConstants.keyExamReportExamDate, examDate);
      }
    } finally {
      _reporting = false;
    }
  }

  /// 考试前一天首次打开时弹出祝福（当天只弹一次）
  static Future<void> maybeShowEveBlessing(WidgetRef ref, {DateTime? now}) async {
    if (_showingBlessing) return;
    final client = ref.read(apiClientProvider);
    _showingBlessing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final examDate = DateUtil.parseDate(prefs.getString(AppConstants.keyExamDate));
      final today = DateUtil.dateOnly(now ?? DateTime.now());
      final todayStr = DateUtil.formatDate(today);

      if (!shouldShowEveBlessing(
        examDate: examDate,
        today: today,
        lastShownDate: prefs.getString(AppConstants.keyExamBlessingShownDate),
      )) {
        return;
      }

      final context = rootNavigatorKey.currentContext;
      if (context == null || !context.mounted) return;

      var message = fallbackBlessing;
      try {
        final blessings = await client.getExamBlessings();
        message = pickBlessing(blessings, Random());
      } catch (_) {
        message = fallbackBlessing;
      }

      if (!context.mounted) return;
      await ExamBlessingDialog.show(context, message: message);
      // 关闭后记录今天已展示（跨天仍可因改期再次触发）
      await prefs.setString(AppConstants.keyExamBlessingShownDate, todayStr);
    } finally {
      _showingBlessing = false;
    }
  }
}
