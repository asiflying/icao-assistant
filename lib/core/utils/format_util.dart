/// 时长 / 数字格式化工具
///
/// 统一文案口径（`docs/architecture-v3.0.1.md` §8）：
/// - 精确时长（进度、指标卡）：[clock] → 有小时 `H:MM:SS`，无小时 `MM:SS`
/// - 概览指标： [minutes] → `X 分钟`；报告大数字用 [hoursMinutes]
/// - 句数统一 `N 句`，次数统一 `N 次`
class FormatUtil {
  FormatUtil._();

  /// 精确时长：有小时 `H:MM:SS`，无小时 `MM:SS`
  static String clock(Duration duration) {
    final total = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  /// 概览指标：`X 分钟`（不足 1 分钟显示 `0 分钟`，不显示秒，避免指标卡跳动）
  static String minutes(Duration duration) {
    final total = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    return '${total ~/ 60} 分钟';
  }

  /// 报告大数字：有小时 `X 小时 Y 分`，否则 `Y 分钟`
  static String hoursMinutes(Duration duration) {
    final total = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    if (hours > 0) return '$hours 小时 $minutes 分';
    return '$minutes 分钟';
  }

  /// `N 句`
  static String sentences(int count) => '$count 句';

  /// `N 次`
  static String times(int count) => '$count 次';

  /// `N 天`
  static String days(int count) => '$count 天';

  /// 百分比（向下取整到整数，只用于占比展示）
  static String percent(int part, int total) {
    if (total <= 0) return '0%';
    final value = (part * 100 / total).round();
    return '$value%';
  }

  /// 单句收听次数文案：0 次显示「未听过」，与 PRD §6.2 展示要求一致
  static String playCount(int count) =>
      count <= 0 ? '未听过' : '听过 $count 次';

  /// 分钟数取整（用于柱状图与日历档位）
  static int minutesOf(Duration duration) {
    final total = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    return total ~/ 60;
  }
}
