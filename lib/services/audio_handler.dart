import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// 全局媒体会话处理器实例，由 main 在 [AudioService.init] 完成后赋值。
/// 供播放器状态机把当前句子与播放状态推送到系统媒体会话（灵动岛胶囊）。
AudioPlayerHandler? audioPlayerHandler;

/// 灵动岛胶囊左侧图标：软件 logo 的本地文件 Uri。
/// 由 main 启动时用 rootBundle 取出 assets/images/app_logo.png 写入临时目录后赋值。
/// 注意：audio_service 在 Android 上，非 content:// 的 artUri 会被当作文件路径
/// 用 BitmapFactory.decodeFile 解码，因此必须提供真实文件路径而非 assets 路径。
Uri? appLogoArtUri;

/// 墙钟(epoch 毫秒) 与 SystemClock.elapsedRealtime() 的偏移量。
///
/// Android 的 PlaybackStateCompat 要求 `updateTime` 为
/// `SystemClock.elapsedRealtime()`（开机毫秒，约 1e7），而 Dart [DateTime.now]
/// 是墙钟（约 1.7e12），二者差一个常量偏移。audio_service 0.18.19 把 Dart 的
/// updateTime 原样传给原生、未做基准转换，导致系统无法按 `updateTime + speed` 外推进度，
/// 只能在每次 setState 时刷新，表现为进度条“一格一格蹦”。
/// 启动时测算一次偏移，之后把 updateTime 换算到 elapsedRealtime 基准，系统即可平滑外推，
/// 根治卡顿。进程存活期间该偏移恒定（设备不重启），无需重复测算。
///
/// 注意：OPPO 流体云 等定制 ROM **不按 updateTime 外推进度**，只显示最后一次推送的
/// `position`。故偏移只影响 AOSP 标准外推的丝滑度；ColorOS 上进度条要动，必须随播放
/// 高频推送**连续外推的** position（见 [_startSmoothTimer] / [_currentDisplayPosition]），二者互补。
int? _bootEpochOffset;

/// 在后台持续尝试通过 MethodChannel 取原生 SystemClock.elapsedRealtime()，
/// 测算墙钟与开机时钟的偏移量。
///
/// 设计要点：
/// - **不阻塞启动**：main 调用后即刻返回，offset 取得后再主动推一次 PlaybackState，
///   灵动岛进度条随即开始平滑外推；此前（offset 为 null）系统退化为墙钟基准，
///   进度可能短暂冻结，待 offset 就绪即自愈。
/// - **持续重试**：宿主 Activity 在 [configureFlutterEngine] 注册该 channel，其执行时机
///   可能晚于 main()，首次 invoke 若抛 MissingPluginException（handler 未就绪）则短间隔
///   重试（200ms × 最多 300 次 ≈ 60s），覆盖各类时序；取到即止。此前仅 8×120ms 短重试，
///   在 handler 未就绪时直接失败 → _bootEpochOffset 恒为 null → updateTime 退回墙钟 →
///   进度条在播放中冻结在 0（暂停才跳到真实位置）。
/// - 偏移量进程存活期间恒定（设备不重启），取得一次即可，无需重复测算。
Future<void> initClockOffset() async {
  const channel = MethodChannel('com.asi.icao/clock');
  const maxAttempts = 300; // 200ms × 300 ≈ 60s 上限，避免非 Android 等场景无限空转
  print('[clock] initClockOffset() start');
  for (var attempt = 0;
      attempt < maxAttempts && _bootEpochOffset == null;
      attempt++) {
    try {
      final elapsed = await channel.invokeMethod<int>('getElapsedRealtime');
      if (elapsed != null) {
        _bootEpochOffset = DateTime.now().millisecondsSinceEpoch - elapsed;
        // offset 就绪：立即推一次 PlaybackState，
        // 让当前播放进度从这一刻起正确外推。
        audioPlayerHandler?._pushPlaybackState();
        print('[clock] bootEpochOffset obtained: elapsed=$elapsed offset=$_bootEpochOffset');
        return;
      }
    } catch (e) {
      // channel 尚未就绪，稍后重试；仅在第 1/10/50 次打印，避免刷屏
      if (attempt == 0 || attempt == 9 || attempt == 49) {
        print('[clock] attempt #$attempt failed: $e');
      }
    }
    await Future.delayed(const Duration(milliseconds: 200));
  }
  print('[clock] WARNING: 未取到 elapsedRealtime 偏移，灵动岛进度条在播放中可能冻结（已退化为墙钟）');
}

/// 媒体会话处理器：把 just_audio 的播放状态桥接到系统媒体会话，
/// 让 OPPO 流体云 / VIVO 原子通知 / 小米超级岛 / 华为实况窗 在切后台播放时
/// 以"灵动岛"胶囊形式展示当前句子与播放控制。
///
/// 该 handler 与 [AudioPlayerNotifier] 共用同一个 [AudioPlayer] 实例，
/// 因此播放器的所有自定义逻辑（上/下句、进度锁定、倍速等）保持不变，
/// 这里只负责把状态"镜像"给系统媒体会话。
class AudioPlayerHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer player;

  /// “上一句 / 下一句”回调，由 main 注入，转发给播放器状态机。
  void Function()? onSkipNext;
  void Function()? onSkipPrevious;

  /// 平滑外推用的“锚点位置”与锚点采集时刻（墙钟 ms）。
  /// just_audio 的 [AudioPlayer.position] 每 ~200ms 才刷新一次，直接用它推送会让定制 ROM
  /// （OPPO 流体云）的进度条一格一格蹦。故以它为真值基准，在两次刷新之间按
  /// (now - _anchorAtMs) * speed 外推出连续位置，~50ms 推送一次，实现匀速顺滑。
  Duration _anchorPosition = Duration.zero;
  int _anchorAtMs = 0;

  /// 播放中按帧率外推位置并推送的定时器（见 [_startSmoothTimer]）。
  Timer? _smoothTimer;

  AudioPlayerHandler(this.player) {
    // 监听播放事件与播放/暂停状态，同步到系统媒体会话（通知 / 灵动岛）。
    player.playbackEventStream.listen((_) => _pushPlaybackState());
    player.playingStream.listen((playing) {
      // 播放开始启动“平滑外推”定时器；暂停/完成/停止则停掉，避免空转。
      if (playing) {
        _startSmoothTimer();
      } else {
        _stopSmoothTimer();
      }
      _pushPlaybackState();
    });
    // 完成态立即推送，避免“播完却仍显示正在播放”的竞态残留。
    player.processingStateStream.listen((_) => _pushPlaybackState());
    // 时长就绪后回填胶囊总时长（setAsset 完成或首次解码后触发）。
    player.durationStream.listen((d) => setMediaDuration(d));
    // 真实位置刷新（just_audio 每 ~200ms）：以“外推到此刻的值”为新锚点（保证插值连续不
    // 回跳）；若与真实位置偏差过大（拖动 / seek）则以真实值覆盖，避免长期漂移。
    // 详见 [_extrapolate] / [_currentDisplayPosition]：这是让 OPPO 流体云 进度条匀速顺滑的关键。
    player.positionStream.listen((p) {
      final interp = _extrapolate(_anchorPosition, _anchorAtMs, player.speed);
      _anchorPosition = (interp - p).inMilliseconds.abs() > 500 ? p : interp;
      _anchorAtMs = DateTime.now().millisecondsSinceEpoch;
      _pushPlaybackState();
    });
  }

  void _pushPlaybackState() {
    // 完成时强制视为“非播放中”：just_audio 原生侧 completed 与 playing=false
    // 两条消息到达顺序不保证，若先到 completed 而 playing 尚未翻转，会残留
    // “正在播放”状态（原生 setState 在 completed 且 playing=true 时仍返回
    // STATE_PLAYING）。这里显式把 completed 归为暂停，确保灵动岛播完即显示暂停。
    final isPlaying =
        player.playing && player.processingState != ProcessingState.completed;
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (isPlaying) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[player.processingState]!,
      playing: isPlaying,
      updatePosition: _currentDisplayPosition(),
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
      // updateTime 换算到 elapsedRealtime 基准（见 _bootEpochOffset 注释）：
      // 系统按 position + (now - updateTime) * speed 平滑外推进度，
      // 灵动岛胶囊进度条 / 当前位置实时顺滑刷新，不再一格一格蹦。
      // 这里 updateTime 始终取“本次推送时刻”，故 AOSP 系统外推项为 ~0，不会与我们
      // 已外推的连续位置重复叠加（ColorOS 则直接显示我们喂的连续位置）。
      updateTime: DateTime.fromMillisecondsSinceEpoch(_bootEpochOffset != null
          ? DateTime.now().millisecondsSinceEpoch - _bootEpochOffset!
          : DateTime.now().millisecondsSinceEpoch),
    ));
  }

  /// 计算当前应展示的位置（供 [_pushPlaybackState] 使用）：
  /// - 非播放中：直接取 [AudioPlayer.position]（暂停 / 完成时的真实位置）。
  /// - 播放中：在锚点位置基础上按 (now - 锚点时刻) * speed 外推，得到连续位置，
  ///   弥补 just_audio 每 ~200ms 才刷新一次 position 导致的“一格一格蹦”。
  Duration _currentDisplayPosition() {
    if (!player.playing) return player.position;
    return _extrapolate(_anchorPosition, _anchorAtMs, player.speed);
  }

  /// 以 [base] 在 [baseAtMs]（墙钟 ms）为基准，按速度与流逝时间外推当前位置。
  /// 外推值夹在 [Duration.zero, player.duration] 内，避免漂移越界。
  Duration _extrapolate(Duration base, int baseAtMs, double speed) {
    if (baseAtMs == 0) return base;
    final elapsed = DateTime.now().millisecondsSinceEpoch - baseAtMs;
    if (elapsed <= 0) return base;
    var pos = base + Duration(milliseconds: (elapsed * speed).round());
    final dur = player.duration;
    if (dur != null && pos > dur) pos = dur;
    return pos;
  }

  /// 播放中启动“平滑推送”定时器：每 ~50ms 外推一次当前位置并推送 [PlaybackState]，
  /// 让 OPPO 流体云 等不按 updateTime 外推的定制 ROM 也能匀速顺滑显示进度。
  /// 推送频率即进度条视觉帧率（50ms ≈ 20fps），可按需调 [_smoothPushInterval]。
  static const Duration _smoothPushInterval = Duration(milliseconds: 50);

  void _startSmoothTimer() {
    _stopSmoothTimer();
    _smoothTimer = Timer.periodic(_smoothPushInterval, (_) {
      if (!player.playing) return;
      _pushPlaybackState();
    });
  }

  void _stopSmoothTimer() {
    _smoothTimer?.cancel();
    _smoothTimer = null;
  }

  /// 更新胶囊 / 通知中展示的媒体信息（当前句子）。
  void setMediaItemInfo({
    required String id,
    required String title,
    String? artist,
    String? album,
    Duration? duration,
    Uri? artUri,
  }) {
    mediaItem.add(MediaItem(
      id: id,
      title: title,
      artist: artist ?? '阿思ICAO助手',
      album: album,
      // 总时长：灵动岛胶囊用于显示"总音频时长"。
      duration: duration,
      // 左侧图标：软件 logo（由 main 启动时提取到临时文件后传入）。
      artUri: artUri,
    ));
  }

  /// 更新胶囊 / 通知中展示的音频总时长。
  ///
  /// [playIndex] 在 setAsset 之前调用 [setMediaItemInfo] 时时长尚不可知，
  /// 故 setAsset 完成（_player.duration 已就绪）后再单独回填 duration。
  void setMediaDuration(Duration? duration) {
    final current = mediaItem.value;
    if (current != null && current.duration != duration) {
      mediaItem.add(current.copyWith(duration: duration));
    }
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> stop() => player.stop();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async => onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevious?.call();
}
