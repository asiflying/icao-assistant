import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_util.dart';
import '../data/models/study_settings.dart';

/// 学习与考试设置管理
///
/// 只负责「考试日期 / 复习阶段区间 / 导出范围」三项，
/// 与播放偏好（`settingsProvider`）、主题（`themeProvider`）互不影响。
class StudySettingsNotifier extends Notifier<StudySettings> {
  SharedPreferences? _prefs;

  @override
  StudySettings build() {
    _load();
    return const StudySettings();
  }

  Future<void> _load() async {
    _prefs ??= await SharedPreferences.getInstance();
    state = StudySettings(
      examDate: DateUtil.parseDate(_prefs!.getString(AppConstants.keyExamDate)),
      stageStart: DateUtil.parseDate(_prefs!.getString(AppConstants.keyStageStart)),
      stageEnd: DateUtil.parseDate(_prefs!.getString(AppConstants.keyStageEnd)),
      exportScope: ExportScope.fromString(
        _prefs!.getString(AppConstants.keyExportScope),
      ),
    );
  }

  /// 重新从 SharedPreferences 读取（用户数据导入后立即刷新 UI 用）
  ///
  /// 覆盖考试日期 / 复习阶段 / 导出范围三项，导入后无需重启即可生效。
  Future<void> reloadFromPrefs() async {
    await _load();
  }

  /// 设置考试日期（只到日）
  Future<void> setExamDate(DateTime date) async {
    final normalized = DateUtil.dateOnly(date);
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(
      AppConstants.keyExamDate,
      DateUtil.formatDate(normalized),
    );
    state = state.copyWith(examDate: normalized);
  }

  /// 设置复习阶段区间
  ///
  /// 非法区间（结束 < 开始）**不落库**；UI 负责先校验并提示，
  /// 这里再守一道，避免其他调用方绕过校验写入脏数据。
  Future<void> setStage(DateTime start, DateTime end) async {
    final startDay = DateUtil.dateOnly(start);
    final endDay = DateUtil.dateOnly(end);
    if (DateUtil.dayDiff(endDay, startDay) < 0) {
      debugPrint('[学习设置] 忽略非法阶段区间：$startDay ~ $endDay');
      return;
    }
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyStageStart, DateUtil.formatDate(startDay));
    await _prefs!.setString(AppConstants.keyStageEnd, DateUtil.formatDate(endDay));
    state = state.copyWith(stageStart: startDay, stageEnd: endDay);
  }

  /// 开始新阶段：默认「今日 ~ 今日 + 90 天」（可在设置页再改）
  Future<void> newStage([DateTime? start, int days = 90]) async {
    final startDay = DateUtil.dateOnly(start ?? DateTime.now());
    await setStage(startDay, DateUtil.addDays(startDay, days));
  }

  /// 清除复习阶段区间
  Future<void> clearStage() async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.remove(AppConstants.keyStageStart);
    await _prefs!.remove(AppConstants.keyStageEnd);
    state = state.copyWith(clearStage: true);
  }

  /// 设置导出内容范围
  Future<void> setExportScope(ExportScope scope) async {
    if (scope == state.exportScope) return;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyExportScope, scope.name);
    state = state.copyWith(exportScope: scope);
  }
}

/// 学习与考试设置 Provider
final studySettingsProvider =
    NotifierProvider<StudySettingsNotifier, StudySettings>(
  StudySettingsNotifier.new,
);
