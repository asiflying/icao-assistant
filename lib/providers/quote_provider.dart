import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../data/models/daily_quote.dart';

/// 每日一言状态管理
///
/// 通过 ApiClient 获取今日一言，状态为 AsyncValue<DailyQuote?>。
class QuoteNotifier extends AsyncNotifier<DailyQuote?> {
  /// ApiClient 实例
  late final ApiClient _apiClient;

  @override
  DailyQuote? build() {
    _apiClient = ref.read(apiClientProvider);
    // 自动获取一言数据（延迟到 build 完成后执行）
    Future.microtask(fetchQuote);
    return null;
  }

  /// 获取今日一言
  ///
  /// 调用 ApiClient.getQuote() 获取服务端今日一言。
  Future<void> fetchQuote() async {
    state = const AsyncLoading();
    try {
      final quote = await _apiClient.getQuote();
      state = AsyncData(quote);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }
}

/// 每日一言 Provider
final quoteProvider =
    AsyncNotifierProvider<QuoteNotifier, DailyQuote?>(QuoteNotifier.new);
