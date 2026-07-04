import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../data/models/update_info.dart';

/// 更新检查状态管理
///
/// 管理版本更新检查的异步状态。
/// 通过 ApiClient 获取最新版本信息，状态为 AsyncValue<UpdateInfo?>。
class UpdateNotifier extends AsyncNotifier<UpdateInfo?> {
  /// ApiClient 实例（从 Provider 获取）
  late final ApiClient _apiClient;

  @override
  UpdateInfo? build() {
    _apiClient = ref.read(apiClientProvider);
    return null;
  }

  /// 检查更新
  ///
  /// 调用 ApiClient.getVersion() 获取最新版本信息。
  /// 成功时状态为 AsyncData(UpdateInfo?)，失败时为 AsyncError。
  Future<void> checkUpdate() async {
    state = const AsyncLoading();
    try {
      final updateInfo = await _apiClient.getVersion();
      state = AsyncData(updateInfo);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  /// 重置状态
  void reset() {
    state = const AsyncData(null);
  }
}

/// 更新检查 Provider
final updateProvider =
    AsyncNotifierProvider<UpdateNotifier, UpdateInfo?>(UpdateNotifier.new);
