import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../core/constants/stats_constants.dart';
import '../providers/audio_player_provider.dart';
import 'stats_store.dart';

/// 学习行为采集器
///
/// **只读**订阅 `AudioPlayer` 的**原生** `positionStream` /
/// `processingStateStream`，绝不修改播放器（不改 `audio_handler.dart`、
/// 不动 `_holdPosition/_isDragging/_completed`）。
///
/// 为什么不能用 `AudioPlayerState.position`：那是 UI 侧状态，会被
/// 「位置锁定 / 拖动中 / 完成态」三个抑制标志冻结或回退，
/// 用它统计会出现「拖动后时长不增」「loopCurrent 第二轮不计」等缺陷。
///
/// 采集口径（PRD §6.1）：
/// - 计入条件：`isPlaying == true` 且 `0 < Δpos ≤ 1500ms`
/// - 时长取**墙钟实测**，并加防抖上限 `Δpos/speed × 1.2 + 250ms`
/// - 排除 seek 跳变、暂停、缓冲、pauseThenNext 等待窗
///
/// 单句计次（PRD §6.2）：会话内累计有效播放时长 ≥ T 时 +1，会话内最多 +1；
/// 会话边界 = 切句 / 停止后重新开始 / 循环单曲新一轮。
class StatsCollector {
  StatsCollector({
    required this.store,
    required this.player,
    required this.playerState,
    required this.speed,
    required this.onFlushed,
  });

  /// 统计存储
  final StatsStore store;

  /// 取底层播放器（共享实例，只读）
  final AudioPlayer Function() player;

  /// 取播放器状态（用于读 `currentSentence/isPlaying/duration`）
  final AudioPlayerState Function() playerState;

  /// 取当前倍速（倍速只在墙钟上限计算中使用）
  final double Function() speed;

  /// 落盘后回调（供 StatsNotifier 同步刷新派生指标）
  final void Function() onFlushed;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<ProcessingState>? _stateSub;

  /// 当前会话所属句子
  int? _order;

  /// 上一次位置采样（毫秒）
  int _lastPosMs = 0;

  /// 上一次采样时刻（墙钟），用于计算实测时长
  DateTime _lastTickAt = DateTime.now();

  /// 会话内累计有效毫秒
  int _sessionAccumMs = 0;

  /// 本会话是否已计过次（会话内最多 +1）
  bool _sessionCounted = false;

  /// 本会话是否已结束（completed 之后的首个新会话才重新开始累计）
  bool _sessionEnded = false;

  /// 当前会话阈值（毫秒）
  int _thresholdMs = StatsConstants.unknownThresholdMs;

  /// 上一次是否处于播放态（用于识别「完成后再播放 = 新会话」）
  bool _wasPlaying = false;

  bool _disposed = false;

  /// 订阅原生流
  ///
  /// 幂等（QA P2）：重复调用直接返回。否则第二次会覆盖 [_positionSub]
  /// 却留下旧订阅，两条回调同时累加 → 时长翻倍。
  void attach() {
    if (_disposed) return;
    if (_positionSub != null) return;
    if (!store.isLoaded) {
      // 采集可以先于读盘完成开始（内存累计），但写盘需要 isLoaded
      unawaited(store.load());
    }
    final audioPlayer = player();
    _lastTickAt = DateTime.now();
    _positionSub = audioPlayer.positionStream.listen(_onPosition);
    _stateSub = audioPlayer.processingStateStream.listen(_onProcessingState);
    debugPrint('[统计] 采集器已挂载原生 positionStream');
  }

  /// 句子变化（由 provider 监听 `currentSentence` 触发）
  void onSentenceChanged() {
    if (_disposed) return;
    final state = playerState();
    final order = state.currentSentence?.blueBookOrder;
    if (order == null) {
      _order = null;
      return;
    }
    if (order != _order) {
      _startSession(order, state.duration);
    }
  }

  /// App 进入后台 / 即将退出：立即落盘（崩溃最多丢 5 秒）
  Future<void> onLifecyclePaused() async {
    if (_disposed) return;
    await store.flush(force: true);
    onFlushed();
  }

  void dispose() {
    _disposed = true;
    _positionSub?.cancel();
    _stateSub?.cancel();
    _positionSub = null;
    _stateSub = null;
  }

  /// 位置采样主逻辑（对照 `docs/architecture-v3.0.1.md` §4.1 伪代码）
  void _onPosition(Duration position) {
    if (_disposed) return;
    final state = playerState();
    final now = DateTime.now();
    final positionMs = position.inMilliseconds;

    final sentence = state.currentSentence;
    if (sentence == null) {
      _anchor(positionMs, now);
      return;
    }

    // 兜底：状态监听未及时触发时，位置采样也能识别切句
    if (sentence.blueBookOrder != _order) {
      _startSession(sentence.blueBookOrder, state.duration);
    }
    // 时长后到时补齐阈值（playIndex 期间 duration 会先被清零）
    if (_thresholdMs == StatsConstants.unknownThresholdMs &&
        state.duration.inMilliseconds > 0) {
      _thresholdMs = _computeThreshold(state.duration);
    }

    // 会话边界③：位置回零（loopCurrent 第二轮 / 完成后重播 / stop 后重播）
    if (positionMs <= StatsConstants.restartPosMs &&
        _lastPosMs >= StatsConstants.restartPrevMs) {
      _startSession(sentence.blueBookOrder, state.duration);
    }

    // 会话边界②：暂停/完成后再播放视为新会话（completed 后 accum 已冻结）
    if (state.isPlaying && !_wasPlaying && _sessionEnded) {
      _startSession(sentence.blueBookOrder, state.duration);
    }
    _wasPlaying = state.isPlaying;

    if (state.isPlaying && !_sessionEnded) {
      final deltaPos = positionMs - _lastPosMs;
      // Δpos ≤ 0 是 seek 回退；Δpos > 1500ms 是 seek 跳变：只更新锚点不计时
      if (deltaPos > 0 && deltaPos <= StatsConstants.maxPositionDeltaMs) {
        final measured = now.difference(_lastTickAt).inMilliseconds;
        final currentSpeed = speed() <= 0 ? 1.0 : speed();
        final ceiling =
            (deltaPos / currentSpeed * StatsConstants.wallSlewFactor).round() +
                StatsConstants.wallSlewExtraMs;
        final wall = measured < 0 ? 0 : (measured > ceiling ? ceiling : measured);
        if (wall > 0) {
          store.addListening(_lastTickAt, wall);
          _sessionAccumMs += wall;
          if (!_sessionCounted && _sessionAccumMs >= _thresholdMs) {
            _sessionCounted = true;
            store.incrementSentence(sentence.blueBookOrder, now);
            debugPrint('[统计] 句子 ${sentence.blueBookOrder} 计次 +1');
          }
        }
      }
    }

    _anchor(positionMs, now);
    unawaited(_flushIfNeeded());
  }

  void _onProcessingState(ProcessingState processingState) {
    if (_disposed) return;
    if (processingState == ProcessingState.completed) {
      // 完成态：后续累计全部丢弃，直到下一个新会话被识别
      _sessionEnded = true;
    }
  }

  /// 开始一个新会话
  void _startSession(int order, Duration duration) {
    _order = order;
    _sessionEnded = false;
    _sessionAccumMs = 0;
    _sessionCounted = false;
    _thresholdMs = _computeThreshold(duration);
  }

  /// T = clamp(总时长 × 0.5, 2s, 5s)；总时长未知取 3s
  int _computeThreshold(Duration duration) {
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) return StatsConstants.unknownThresholdMs;
    return (totalMs * StatsConstants.thresholdFactor)
        .round()
        .clamp(StatsConstants.minThresholdMs, StatsConstants.maxThresholdMs)
        .toInt();
  }

  void _anchor(int positionMs, DateTime now) {
    _lastPosMs = positionMs;
    _lastTickAt = now;
  }

  /// 5 秒节流落盘；真正写盘后通知上层刷新派生指标
  Future<void> _flushIfNeeded() async {
    if (!store.hasDirty) return;
    await store.flushIfNeeded();
    if (!store.hasDirty) onFlushed();
  }
}
