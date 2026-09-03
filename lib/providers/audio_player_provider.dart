import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/sentence_model.dart';
import 'sentence_list_provider.dart';
import 'settings_provider.dart';

/// 音频播放器状态（不可变）
class AudioPlayerState {
  /// 当前播放在排序列表中的索引
  final int? currentIndex;

  /// 是否正在播放
  final bool isPlaying;

  /// 当前播放进度
  final Duration position;

  /// 音频总时长
  final Duration duration;

  /// 当前播放的句子
  final Sentence? currentSentence;

  /// 是否正在加载音频
  final bool isLoading;

  const AudioPlayerState({
    this.currentIndex,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.currentSentence,
    this.isLoading = false,
  });

  /// 初始状态
  factory AudioPlayerState.initial() => const AudioPlayerState();

  AudioPlayerState copyWith({
    int? currentIndex,
    bool? isPlaying,
    Duration? position,
    Duration? duration,
    Sentence? currentSentence,
    bool? isLoading,
  }) {
    return AudioPlayerState(
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      currentSentence: currentSentence ?? this.currentSentence,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// 音频播放器核心状态管理
///
/// 封装 just_audio.AudioPlayer，提供播放/暂停/上一句/下一句/跳转功能。
///
/// 关键特性：
/// - 不使用 autoDispose，播放器在页面切换时保持状态
/// - 监听 processingStateStream 处理播放完成事件（根据 PlayMode 执行不同逻辑）
/// - 监听 settingsProvider 变化，实时应用倍速
/// - 监听 sentenceListProvider 获取当前排序列表
/// - 持久化 currentIndex 到 SharedPreferences，应用重启后恢复上次播放位置
/// - 上一句/下一句到达边界时不循环（保持当前状态）
class AudioPlayerNotifier extends Notifier<AudioPlayerState> {
  late final AudioPlayer _player;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<ProcessingState>? _processingStateSub;

  /// 待恢复的上次播放索引（从 SharedPreferences 加载）
  int? _pendingIndex;

  /// 位置锁定标志：completed 状态下点播放恢复时，
  /// stop() 会把底层 position 归零导致进度条从满格瞬跳到起点。
  /// 设为 true 后，positionStream 的更新被抑制，UI 滑块停在原位；
  /// 延迟 120ms 后自动解除，此时音频已开始正常走位。
  bool _holdPosition = false;

  @override
  AudioPlayerState build() {
    _player = AudioPlayer();

    // 异步加载上次保存的播放索引
    _loadLastIndex();

    // 监听播放进度
    _positionSub = _player.positionStream.listen((position) {
      // completed→恢复播放时，stop() 会把底层 position 归零。
      // 若不抑制，滑块会从满格瞬跳到起点（"进度条闪"）。
      // 锁定期间保持 UI 位置不变，等音频真正走起来再放开。
      if (_holdPosition) return;
      if (state.position != position) {
        state = state.copyWith(position: position);
      }
    });

    // 监听音频总时长变化
    _durationSub = _player.durationStream.listen((duration) {
      if (duration != null && state.duration != duration) {
        state = state.copyWith(duration: duration);
      }
    });

    // 监听播放/暂停状态变化
    _playingSub = _player.playingStream.listen((playing) {
      if (state.isPlaying != playing) {
        state = state.copyWith(isPlaying: playing);
      }
    });

    // 监听播放完成事件
    _processingStateSub = _player.processingStateStream.listen((processingState) {
      // 资源就绪（ready/completed）时，若仍处于加载态则复位为 false。
      // 关键：这里【只复位、不置位】isLoading —— true 仅由 playIndex()
      // 在加载新资源时显式设置。否则 stop()/play() 等恢复操作会让
      // processingState 短暂经过 loading/buffering，导致播放/暂停按钮被
      // 加载圈替换又恢复，产生"闪一下"的观感（自动暂停/点播放时均会触发）。
      if ((processingState == ProcessingState.ready ||
              processingState == ProcessingState.completed) &&
          state.isLoading) {
        state = state.copyWith(isLoading: false);
      }

      if (processingState == ProcessingState.completed) {
        // completed 时主动将 isPlaying 同步为 false，
        // 防止 playingStream 未发出事件时按钮一直显示为暂停图标。
        // 注意：此处【不】将 position 重置为 0，保留在结尾，
        // 避免进度条在自动暂停瞬间从满格跳回 0 造成视觉跳动；
        // 用户再次播放时由 togglePlayPause 的 seek(0) 从头开始。
        if (state.isPlaying) {
          state = state.copyWith(isPlaying: false);
        }
        _onAudioComplete();
      }
    });

    // 监听句子列表变化（初始加载 + 排序切换）
    ref.listen<SentenceListState>(sentenceListProvider, (previous, next) {
      _onSentenceListChanged(previous, next);
    });

    // 监听设置变化，实时应用倍速
    ref.listen<SettingsState>(settingsProvider, (previous, next) {
      if (previous?.speed != next.speed) {
        _player.setSpeed(next.speed);
      }
    });

    // 应用初始倍速
    final initialSpeed = ref.read(settingsProvider).speed;
    _player.setSpeed(initialSpeed);

    // 资源清理
    ref.onDispose(() {
      _positionSub?.cancel();
      _durationSub?.cancel();
      _playingSub?.cancel();
      _processingStateSub?.cancel();
      _player.dispose();
    });

    return AudioPlayerState.initial();
  }

  /// 从 SharedPreferences 加载上次播放的索引
  Future<void> _loadLastIndex() async {
    final prefs = await SharedPreferences.getInstance();
    _pendingIndex = prefs.getInt(AppConstants.keyLastPlayedIndex);
  }

  /// 保存当前播放索引到 SharedPreferences
  Future<void> _saveIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.keyLastPlayedIndex, index);
  }

  /// 句子列表变化时的处理
  ///
  /// 1. 初始加载完成时：恢复上次播放位置（设置 currentIndex 和 currentSentence，不自动播放）
  /// 2. 排序模式变化时：重新定位当前句子的索引
  void _onSentenceListChanged(
    SentenceListState? previous,
    SentenceListState next,
  ) {
    final sortedSentences = next.sortedSentences;
    if (sortedSentences.isEmpty) return;

    // 情况1：初始数据加载完成，恢复上次播放位置
    if (_pendingIndex != null && state.currentIndex == null) {
      final index = _pendingIndex!;
      _pendingIndex = null;
      if (index >= 0 && index < sortedSentences.length) {
        state = state.copyWith(
          currentIndex: index,
          currentSentence: sortedSentences[index],
        );
      }
      return;
    }

    // 情况2：排序模式变化，重新定位当前句子的索引
    if (state.currentSentence != null &&
        previous != null &&
        previous.sortedSentences.length == next.sortedSentences.length &&
        previous.sortMode != next.sortMode) {
      final newIndex = sortedSentences.indexWhere(
        (s) => s.blueBookOrder == state.currentSentence!.blueBookOrder,
      );
      if (newIndex != -1 && newIndex != state.currentIndex) {
        state = state.copyWith(currentIndex: newIndex);
      }
    }
  }

  /// 播放指定索引的句子
  Future<void> playIndex(int index) async {
    final sortedSentences = ref.read(sentenceListProvider).sortedSentences;
    if (index < 0 || index >= sortedSentences.length) return;

    final sentence = sortedSentences[index];
    // 标记 isLoading=true 并重置播放进度，让 UI 立刻显示加载圈
    // isLoading 会在 processingState 变为 ready/completed 时由监听器自动重置
    state = state.copyWith(
      currentIndex: index,
      currentSentence: sentence,
      isLoading: true,
      isPlaying: false,
      position: Duration.zero,
      duration: Duration.zero,
    );

    // 持久化当前索引
    _saveIndex(index);

    try {
      await _player.setAsset(sentence.audioAssetPath);
      // 确保倍速正确
      final speed = ref.read(settingsProvider).speed;
      await _player.setSpeed(speed);
      // isLoading 由 processingState 监听器自动管理
      // 启动播放
      await _player.play();
      // 关键修复：play() 后主动同步 isPlaying 状态，
      // 避免 playingStream 异步触发导致按钮在短暂窗口内显示错误图标
      // （旧音频播完 → 切换新音频 → 看到 play 图标但实际已开始播放的"暂停按钮不可用"问题）
      if (state.isPlaying != _player.playing) {
        state = state.copyWith(isPlaying: _player.playing);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, isPlaying: false);
    }
  }

  /// 切换播放/暂停
  Future<void> togglePlayPause() async {
    if (state.currentSentence == null) return;

    if (state.isPlaying) {
      await _player.pause();
      // 主动同步，避免 playingStream 异步事件未触发导致状态不一致
      if (state.isPlaying != _player.playing) {
        state = state.copyWith(isPlaying: _player.playing);
      }
    } else {
      // 如果播放已完成，必须先 stop 重置播放器状态（completed → idle），
      // 再 seek+play。仅 seek+play 在 media_kit/libmpv 的 completed 状态下
      // 无法真正恢复播放（play() 返回但进度条不动、无声音）。
      if (_player.processingState == ProcessingState.completed) {
        // 锁定位置：stop() 会把底层 position 归零，
        // 抑制更新可避免进度条从满格瞬跳到起点（"闪"）。
        _holdPosition = true;
        // 120ms 后解除锁定（足够 stop→seek→play 完成，
        // 且音频已开始正常走位，位置从 0 开始自然增长）
        Future.delayed(const Duration(milliseconds: 120), () {
          _holdPosition = false;
        });
        await _player.stop();
      }
      await _player.seek(Duration.zero);
      await _player.play();
      // 关键修复：play() 后主动同步 isPlaying 状态，
      // 避免 playingStream 在 completed→play 边界未发出 true 事件，
      // 导致按钮卡在暂停图标（三角号）而后台音频实际已恢复播放。
      // （与 playIndex 中的处理保持一致）
      if (state.isPlaying != _player.playing) {
        state = state.copyWith(isPlaying: _player.playing);
      }
    }
  }

  /// 播放下一句
  ///
  /// 到达最后一句时无反应（不循环）。
  Future<void> playNext() async {
    if (state.currentIndex == null) return;
    final nextIndex = state.currentIndex! + 1;
    final sortedSentences = ref.read(sentenceListProvider).sortedSentences;
    if (nextIndex >= sortedSentences.length) return;
    await playIndex(nextIndex);
  }

  /// 播放上一句
  ///
  /// 到达第一句时无反应（不循环）。
  Future<void> playPrevious() async {
    if (state.currentIndex == null) return;
    final prevIndex = state.currentIndex! - 1;
    if (prevIndex < 0) return;
    await playIndex(prevIndex);
  }

  /// 跳转到指定播放位置
  Future<void> seekTo(Duration position) async {
    _holdPosition = false; // 用户主动拖动/跳转时立即解锁
    await _player.seek(position);
    state = state.copyWith(position: position);
  }

  /// 停止播放并重置到开头
  ///
  /// 暂停当前播放并将播放位置重置到开头，用于离开详情页时停止播放。
  Future<void> stop() async {
    _holdPosition = false; // 离开页面停止时立即解锁并归位
    await _player.pause();
    await _player.seek(Duration.zero);
    state = state.copyWith(isPlaying: false, position: Duration.zero);
  }

  /// 音频播放完成处理
  ///
  /// 根据当前播放模式执行不同逻辑：
  /// - autoNext: 自动播放下一句
  /// - loopCurrent: 从头重新播放当前句
  /// - pauseAfter: 停止播放并显示播放按钮
  void _onAudioComplete() {
    final playMode = ref.read(settingsProvider).playMode;
    switch (playMode) {
      case PlayMode.autoNext:
        playNext();
      case PlayMode.loopCurrent:
        _player.seek(Duration.zero);
        _player.play();
      case PlayMode.pauseAfter:
        // 暂停模式：isPlaying 已在上方的 completed 监听中置为 false，
        // 此处无需重复设置，避免多余的状态重建导致界面再次刷新。
        break;
    }
  }
}

/// 音频播放器 Provider（不使用 autoDispose，保持播放状态）
final audioPlayerProvider =
    NotifierProvider<AudioPlayerNotifier, AudioPlayerState>(AudioPlayerNotifier.new);
