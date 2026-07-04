import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/models/sentence_model.dart';

/// 主题模式状态管理
///
/// 管理 system/light/dark 三种主题模式偏好。
/// 启动时从 SharedPreferences 加载，变更时持久化。
class ThemeNotifier extends Notifier<ThemeModePreference> {
  SharedPreferences? _prefs;

  @override
  ThemeModePreference build() {
    // 异步加载已保存的主题模式
    _loadMode();
    return ThemeModePreference.system;
  }

  /// 从 SharedPreferences 加载主题模式
  Future<void> _loadMode() async {
    _prefs = await SharedPreferences.getInstance();
    final savedMode = _prefs!.getString(AppConstants.keyThemeMode);
    if (savedMode != null) {
      state = ThemeModePreference.fromString(savedMode);
    }
  }

  /// 设置主题模式并持久化
  Future<void> setMode(ThemeModePreference mode) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyThemeMode, mode.name);
    state = mode;
  }
}

/// 主题模式 Provider
final themeProvider =
    NotifierProvider<ThemeNotifier, ThemeModePreference>(ThemeNotifier.new);
