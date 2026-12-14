import '../../core/utils/date_util.dart';

/// 导出内容范围（R-09）
enum ExportScope {
  /// 仅中文释义
  zh,

  /// 仅英文原文
  en,

  /// 中英对照（默认）
  both;

  /// 设置页与导出对话框展示文案
  String get label {
    switch (this) {
      case ExportScope.zh:
        return '仅中文';
      case ExportScope.en:
        return '仅英文';
      case ExportScope.both:
        return '中英对照';
    }
  }

  /// 副标题（说明导出后的文档形态）
  String get description {
    switch (this) {
      case ExportScope.zh:
        return '每句只导出中文释义';
      case ExportScope.en:
        return '每句只导出英文原文';
      case ExportScope.both:
        return '英文原文 + 中文释义对照';
    }
  }

  static ExportScope fromString(String? value) {
    return ExportScope.values.firstWhere(
      (item) => item.name == value,
      orElse: () => ExportScope.both,
    );
  }
}

/// 学习与考试设置（不可变）
///
/// 只承载「与备考相关」的配置，播放偏好仍在 `settingsProvider`，
/// 主题仍在 `themeProvider`，三者互不耦合。
class StudySettings {
  /// 考试日期（只到日；null = 未设置）
  final DateTime? examDate;

  /// 复习阶段开始日（含）
  final DateTime? stageStart;

  /// 复习阶段结束日（含）
  final DateTime? stageEnd;

  /// 收藏夹导出内容范围
  final ExportScope exportScope;

  const StudySettings({
    this.examDate,
    this.stageStart,
    this.stageEnd,
    this.exportScope = ExportScope.both,
  });

  /// 是否已设置完整的复习阶段区间
  bool get hasStage => stageStart != null && stageEnd != null;

  /// 阶段是否已结束（结束日早于今天）
  bool get isStageEnded {
    final end = stageEnd;
    if (end == null) return false;
    return DateUtil.dayDiff(end, DateUtil.today) < 0;
  }

  /// 阶段区间文案（`2026-03-01 ~ 2026-06-19`）
  String get stageLabel {
    final start = stageStart;
    final end = stageEnd;
    if (start == null && end == null) return '未设置';
    final startText = start == null ? '—' : DateUtil.formatDate(start);
    final endText = end == null ? '—' : DateUtil.formatDate(end);
    return '$startText ~ $endText';
  }

  StudySettings copyWith({
    DateTime? examDate,
    DateTime? stageStart,
    DateTime? stageEnd,
    ExportScope? exportScope,
    bool clearStage = false,
  }) {
    return StudySettings(
      examDate: examDate ?? this.examDate,
      stageStart: clearStage ? null : (stageStart ?? this.stageStart),
      stageEnd: clearStage ? null : (stageEnd ?? this.stageEnd),
      exportScope: exportScope ?? this.exportScope,
    );
  }
}
