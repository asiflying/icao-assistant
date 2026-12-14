import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/utils/date_util.dart';

/// 日期工具测试
///
/// 覆盖验收点 ⑦：跨月/跨年 `dayDiff`、`monthGrid` 首格偏移。
void main() {
  test('formatDate / parseDate 往返一致（yyyy-MM-dd）', () {
    final date = DateTime(2026, 5, 9);
    expect(DateUtil.formatDate(date), '2026-05-09');
    expect(DateUtil.parseDate('2026-05-09'), DateTime(2026, 5, 9));
    expect(DateUtil.formatCompact(date), '20260509');
  });

  test('parseDate 对空值与非法值返回 null', () {
    expect(DateUtil.parseDate(null), isNull);
    expect(DateUtil.parseDate(''), isNull);
    expect(DateUtil.parseDate('2026-5-9'), isNull);
    expect(DateUtil.parseDate('not-a-date'), isNull);
  });

  test('dayDiff 跨月与跨年按自然日计算', () {
    expect(DateUtil.dayDiff(DateTime(2026, 5, 1), DateTime(2026, 4, 30)), 1);
    expect(DateUtil.dayDiff(DateTime(2026, 1, 1), DateTime(2025, 12, 31)), 1);
    expect(DateUtil.dayDiff(DateTime(2024, 3, 1), DateTime(2024, 2, 28)), 2);
    // 带时分秒也应归一为「只到日」
    expect(
      DateUtil.dayDiff(DateTime(2026, 5, 19, 23, 59), DateTime(2026, 5, 18, 0, 1)),
      1,
    );
  });

  test('addDays 跨月进位正确', () {
    expect(DateUtil.addDays(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 1));
    expect(DateUtil.addDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
    expect(DateUtil.addDays(DateTime(2026, 5, 2), -6), DateTime(2026, 4, 26));
  });

  test('monthGrid 首格偏移与周日起始对齐', () {
    // 2026-05-01 是周五 → 周日开头的前 5 格为留白
    final cells = DateUtil.monthGrid(DateTime(2026, 5, 1));
    expect(cells.length % 7, 0);
    expect(cells[4], isNull);
    expect(cells[5], DateTime(2026, 5, 1));
    expect(cells.length, 42);
    // 5 月共 31 天，首格偏移 5 → 第 36 格（索引 35）为 5-31，其后为月末补白
    expect(cells[35], DateTime(2026, 5, 31));
    expect(cells.skip(36).every((cell) => cell == null), isTrue);
  });

  test('monthGrid 处理闰年 2 月', () {
    final cells = DateUtil.monthGrid(DateTime(2024, 2, 1));
    final days = cells.whereType<DateTime>().toList();
    expect(days, hasLength(29));
    expect(days.last, DateTime(2024, 2, 29));
  });

  test('monthTitle / weekdayLabel 文案', () {
    expect(DateUtil.monthTitle(DateTime(2026, 5, 1)), '2026 年 5 月');
    expect(DateUtil.weekdayLabel(DateTime(2026, 5, 1)), '五');
    expect(DateUtil.weekdayLabel(DateTime(2026, 5, 3)), '日');
  });

  test('isFutureDay 只比较到日', () {
    final today = DateTime(2026, 5, 19);
    expect(DateUtil.isFutureDay(DateTime(2026, 5, 20, 0, 1), today), isTrue);
    expect(DateUtil.isFutureDay(DateTime(2026, 5, 19, 23, 59), today), isFalse);
    expect(DateUtil.isFutureDay(DateTime(2026, 5, 18), today), isFalse);
  });
}
