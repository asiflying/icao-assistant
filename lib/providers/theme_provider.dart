import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/models/sentence_model.dart';
import '../data/models/theme_settings.dart';

/// 主题设置管理（亮暗模式 + 种子色）
///
/// 升级兼容：默认 `seedMode = system` → 未改动过的用户外观与 v2 完全一致
/// （Android 12+ 走系统动态色，其余走默认蓝）。
class ThemeNotifier extends Notifier<ThemeSettings> {
  SharedPreferences? _prefs;

  @override
  ThemeSettings build() {
    _load();
    return const ThemeSettings();
  }

  Future<void> _load() async {
    _prefs ??= await SharedPreferences.getInstance();
    final seedValue = _prefs!.getInt(AppConstants.keyThemeSeedValue);
    state = ThemeSettings(
      mode: ThemeModePreference.fromString(
        _prefs!.getString(AppConstants.keyThemeMode),
      ),
      seedMode: SeedMode.fromString(
        _prefs!.getString(AppConstants.keyThemeSeedMode),
      ),
      seedColor: seedValue == null ? null : Color(seedValue),
    );
  }

  /// 重新从 SharedPreferences 读取（用户数据导入后立即刷新 UI 用）
  ///
  /// 复用 [_load]：导入流程已经写好偏好，这里只需让内存状态跟上，
  /// 避免要求用户重启应用才看到新主题。
  Future<void> reloadFromPrefs() async {
    await _load();
  }

  /// 设置亮暗模式（与 v2 的 `theme_mode` 键共用，不迁移）
  Future<void> setMode(ThemeModePreference mode) async {
    if (mode == state.mode) return;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyThemeMode, mode.name);
    state = state.copyWith(mode: mode);
  }

  /// 设置种子色（预设 / 自定义均写同一对 key）
  Future<void> setSeed(SeedMode mode, Color color) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyThemeSeedMode, mode.name);
    await _prefs!.setInt(AppConstants.keyThemeSeedValue, color.toARGB32());
    state = state.copyWith(seedMode: mode, seedColor: color);
  }

  /// 回到「跟随系统」
  ///
  /// 保留 `theme_seed_value` 不删：用户切回预设时能恢复上次选的色。
  Future<void> useSystemSeed() async {
    if (state.seedMode == SeedMode.system) return;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyThemeSeedMode, SeedMode.system.name);
    state = state.copyWith(seedMode: SeedMode.system);
  }
}

/// 主题设置 Provider
final themeProvider =
    NotifierProvider<ThemeNotifier, ThemeSettings>(ThemeNotifier.new);
