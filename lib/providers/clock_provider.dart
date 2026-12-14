import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_util.dart';

/// 本地日期时钟
///
/// 首页倒计时与日历只关心「今天是哪一天」，因此：
/// - 不监听分钟级时间：60 秒轮询一次，且**仅在跨天才更新状态**，
///   避免每分钟重建整个首页；
/// - App 回到前台时由 `app.dart` 主动调用 [ClockNotifier.refresh]，
///   保证跨零点回来后立即拿到新日期（R-07⑤）。
class ClockNotifier extends Notifier<DateTime> {
  Timer? _timer;

  @override
  DateTime build() {
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _tick());
    ref.onDispose(() => _timer?.cancel());
    return DateUtil.today;
  }

  /// 立即按当前系统时间校准（前台恢复时调用）
  void refresh() => _tick();

  void _tick() {
    final today = DateUtil.today;
    if (!DateUtil.isSameDay(today, state)) {
      state = today;
    }
  }
}

/// 今日日期 Provider（只到日）
final clockProvider = NotifierProvider<ClockNotifier, DateTime>(ClockNotifier.new);
