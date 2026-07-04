import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/models/sentence_model.dart';

/// 设置状态（不可变）
///
/// 包含播放模式和播放倍速。
class SettingsState {
  /// 播放模式
  final PlayMode playMode;

  /// 播放倍速（0.8/1.0/1.2/1.5）
  final double speed;

  const SettingsState({
    this.playMode = PlayMode.autoNext,
    this.speed = AppConstants.defaultSpeed,
  });

  SettingsState copyWith({
    PlayMode? playMode,
    double? speed,
  }) {
    return SettingsState(
      playMode: playMode ?? this.playMode,
      speed: speed ?? this.speed,
    );
  }
}

/// 设置状态管理
///
/// 管理播放模式和播放倍速。
/// 启动时从 SharedPreferences 加载，变更时持久化。
/// 倍速变更会实时通知 AudioPlayerNotifier 应用新的倍速。
class SettingsNotifier extends Notifier<SettingsState> {
  SharedPreferences? _prefs;

  @override
  SettingsState build() {
    // 异步加载已保存的设置
    _loadSettings();
    return const SettingsState();
  }

  /// 从 SharedPreferences 加载设置
  Future<void> _loadSettings() async {
    _prefs = await SharedPreferences.getInstance();
    final savedPlayMode = _prefs!.getString(AppConstants.keyPlayMode);
    final savedSpeed = _prefs!.getDouble(AppConstants.keySpeed);

    state = SettingsState(
      playMode: PlayMode.fromString(savedPlayMode),
      speed: savedSpeed ?? AppConstants.defaultSpeed,
    );
  }

  /// 设置播放模式并持久化
  Future<void> setPlayMode(PlayMode mode) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(AppConstants.keyPlayMode, mode.name);
    state = state.copyWith(playMode: mode);
  }

  /// 设置播放倍速并持久化
  Future<void> setSpeed(double speed) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setDouble(AppConstants.keySpeed, speed);
    state = state.copyWith(speed: speed);
  }

}

/// 设置 Provider
final settingsProvider =
    NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);
