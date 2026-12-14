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

  /// 「播放完暂停后延时」秒数（仅 [PlayMode.pauseThenNext] 生效）
  final int pauseThenNextDelay;

  const SettingsState({
    this.playMode = PlayMode.autoNext,
    this.speed = AppConstants.defaultSpeed,
    this.pauseThenNextDelay = AppConstants.defaultPauseThenNextDelay,
  });

  SettingsState copyWith({
    PlayMode? playMode,
    double? speed,
    int? pauseThenNextDelay,
  }) {
    return SettingsState(
      playMode: playMode ?? this.playMode,
      speed: speed ?? this.speed,
      pauseThenNextDelay:
          pauseThenNextDelay ?? this.pauseThenNextDelay,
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
    final savedDelay =
        _prefs!.getInt(AppConstants.keyPauseThenNextDelay);

    state = SettingsState(
      playMode: PlayMode.fromString(savedPlayMode),
      speed: savedSpeed ?? AppConstants.defaultSpeed,
      pauseThenNextDelay:
          savedDelay ?? AppConstants.defaultPauseThenNextDelay,
    );
  }

  /// 重新从 SharedPreferences 读取（用户数据导入后立即刷新 UI 用）
  Future<void> reloadFromPrefs() async {
    await _loadSettings();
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

  /// 设置「播放完暂停后延时」秒数并持久化
  ///
  /// 仅 [PlayMode.pauseThenNext] 模式下生效。
  Future<void> setPauseThenNextDelay(int seconds) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!
        .setInt(AppConstants.keyPauseThenNextDelay, seconds);
    state = state.copyWith(pauseThenNextDelay: seconds);
  }

}

/// 设置 Provider
final settingsProvider =
    NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);
