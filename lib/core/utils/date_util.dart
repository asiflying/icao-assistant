/// 日期工具（不引入 intl）
///
/// 全应用统一使用「本地自然日 + `yyyy-MM-dd`」作为统计口径，
/// 因此本类所有方法都先归一为「只到日」的 [DateTime]，避免把
/// 时分秒带进日期比较导致跨天判断错位。
class DateUtil {
  DateUtil._();

  /// 星期简称（[DateTime.weekday] 从 1=周一 开始）
  static const List<String> _weekdayLabels = [
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  /// 日历表头（周日开头，与月视图首格偏移一致）
  static const List<String> calendarHeaders = ['日', '一', '二', '三', '四', '五', '六'];

  /// 归一为「只到日」（保留本地时区，时分秒归零）
  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// 今日（只到日）
  static DateTime get today => dateOnly(DateTime.now());

  /// `yyyy-MM-dd`
  static String formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// `yyyyMMdd`（用于导出文件名，避免文件名里出现 `-` 之外的分隔符）
  static String formatCompact(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  /// 解析 `yyyy-MM-dd`；空值与非法值返回 null（不抛异常）。
  static DateTime? parseDate(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    if (text.length != 10) return null;
    final parsed = DateTime.tryParse(text);
    if (parsed == null) return null;
    return dateOnly(parsed);
  }

  /// 天差（[a] - [b]）。
  ///
  /// 用 UTC 构造再求差：本地时间在夏令时切换日只有 23/25 小时，
  /// 直接用本地 [Duration] 会得到 0 天或 2 天，UTC 构造可规避。
  static int dayDiff(DateTime a, DateTime b) {
    final da = DateTime.utc(a.year, a.month, a.day);
    final db = DateTime.utc(b.year, b.month, b.day);
    return da.difference(db).inDays;
  }

  /// 加减天数（用「日 + n」构造，跨月/跨年由 [DateTime] 自行进位）
  static DateTime addDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  /// 加减月份（结果固定为当月 1 日，供日历切月使用）
  static DateTime addMonths(DateTime month, int delta) =>
      DateTime(month.year, month.month + delta, 1);

  /// 中文星期（单字）
  static String weekdayLabel(DateTime date) => _weekdayLabels[date.weekday - 1];

  /// 是否同一天
  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// [date] 是否晚于 [reference]（只比到日）
  static bool isFutureDay(DateTime date, DateTime reference) =>
      dayDiff(date, reference) > 0;

  /// 月视图网格（周日起始）
  ///
  /// 返回长度为 7 的整数倍：[null] 为月外留白，其余为当月日期。
  /// 首格偏移 = 当月 1 日的星期（周日=0），保证表头与列严格对齐。
  static List<DateTime?> monthGrid(DateTime month) {
    final firstDay = DateTime(month.year, month.month, 1);
    // 下月 0 日 = 本月最后一天，避免自己写大小月与闰年判断
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = firstDay.weekday % 7; // 周日 = 0，周一 = 1 …

    final cells = <DateTime?>[];
    for (var i = 0; i < leading; i++) {
      cells.add(null);
    }
    for (var day = 1; day <= daysInMonth; day++) {
      cells.add(DateTime(month.year, month.month, day));
    }
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return cells;
  }

  /// 「2026 年 5 月」
  static String monthTitle(DateTime month) => '${month.year} 年 ${month.month} 月';
}
