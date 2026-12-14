import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/sentence_model.dart';
import 'folders_provider.dart';
import 'sentence_list_provider.dart';
import 'settings_provider.dart';

import '../services/audio_handler.dart';

/// 音频播放器状态（不可变）
class AudioPlayerState {
  /// 当前播放在【当前播放列表】中的索引
  ///
  /// 注意：索引的含义取决于 [playlistSource] —— 全量列表与某个收藏夹列表
  /// 的长度和顺序不同，同一个索引在不同列表中指向不同的句子。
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

  /// 当前播放列表来源（决定 [currentIndex] 相对于哪个列表取值）
  final PlaylistSource playlistSource;

  /// 当前收藏夹 ID（仅 [playlistSource] == [PlaylistSource.folder] 时有意义）
  ///
  /// 索引必须与「哪个收藏夹」一起绑定：只记来源不记夹，
  /// 从夹 A 切到夹 B 后会播到 A 的位置对应的句子。
  final String? currentFolderId;

  const AudioPlayerState({
    this.currentIndex,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.currentSentence,
    this.isLoading = false,
    this.playlistSource = PlaylistSource.all,
    this.currentFolderId,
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
    PlaylistSource? playlistSource,
    String? currentFolderId,
    bool clearFolderId = false,
  }) {
    return AudioPlayerState(
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      currentSentence: currentSentence ?? this.currentSentence,
      isLoading: isLoading ?? this.isLoading,
      playlistSource: playlistSource ?? this.playlistSource,
      // 可空字段：需要用显式标志表达「清空」（如切回全量列表时）
      currentFolderId:
          clearFolderId ? null : (currentFolderId ?? this.currentFolderId),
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
/// - 监听 favoritesProvider（收藏夹集合），收藏源下内容变化时重新定位索引
/// - 持久化 currentIndex 到 SharedPreferences，应用重启后恢复上次播放位置
/// - 上一句/下一句到达边界时不循环（保持当前状态）
///
/// 播放列表来源（[PlaylistSource]）：
/// 所有涉及「按索引取句子」「计算上一句/下一句」的逻辑统一通过
/// [_currentPlaylist] 获取播放列表，禁止直接读取 `sortedSentences`，
/// 否则从收藏夹进入播放页时会播放到错误的句子。
class AudioPlayerNotifier extends Notifier<AudioPlayerState> {
  late final AudioPlayer _player;

  /// 暴露底层播放器，供 audio_service 的媒体会话处理器共用同一实例。
  AudioPlayer get player => _player;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<ProcessingState>? _processingStateSub;

  /// 「播放完暂停后延时自动下一句」模式下的待触发定时器。
  ///
  /// 句子播完进入暂停态后，经过 [SettingsState.pauseThenNextDelay] 秒再自动
  /// 播放下一句。任何手动播放/暂停/跳转/切句操作都会取消它，避免"延时到点"
  /// 时打断用户意图。
  Timer? _nextDelayTimer;

  /// 待恢复的上次播放索引（从 SharedPreferences 加载）
  int? _pendingIndex;

  /// 位置锁定标志：completed 状态下点播放恢复时，
  /// stop() 会把底层 position 归零导致进度条从满格瞬跳到起点。
  /// 设为 true 后，positionStream 的更新被抑制，UI 滑块停在原位；
  /// 延迟 120ms 后自动解除，此时音频已开始正常走位。
  bool _holdPosition = false;

  /// 拖动锁定标志：拖动进度条期间抑制 positionStream 更新，
  /// 避免底层播放进度与用户手指争抢滑块位置导致"跳/闪动"。
  bool _isDragging = false;

  /// 完成态标志：音频自然播放到结尾（completed）后，底层播放器可能把
  /// position 瞬归零并再次发出，导致进度条从结尾"跳回开头"。置位期间忽略
  /// 比当前位置更小的 position 更新，使滑块稳定停在结尾。
  bool _completed = false;

  @override
  AudioPlayerState build() {
    _player = AudioPlayer();

    // 异步加载上次保存的播放索引
    _loadLastIndex();

    // 监听播放进度
    _positionSub = _player.positionStream.listen((position) {
      // 拖动 / 加载中 / 恢复播放锁定期：不更新，避免滑块跳动
      if (_holdPosition || _isDragging) return;
      // 完成态下底层可能把 position 归零，抑制回跳，保持停在结尾
      if (_completed &&
          position < state.position &&
          state.position > Duration.zero) {
        return;
      }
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
      // 与灵动岛一致：completed 状态下即便底层瞬时上报 playing=true
      // （如从灵动岛/通知返回重激活媒体会话），也强制视为非播放中，
      // 避免播放页下方按钮卡在“播放中”而非“暂停”。
      final effectivePlaying =
          playing && _player.processingState != ProcessingState.completed;
      if (state.isPlaying != effectivePlaying) {
        state = state.copyWith(isPlaying: effectivePlaying);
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
        _completed = true;
        _onAudioComplete();
      }
    });

    // 监听句子列表变化（初始加载 + 排序切换）
    ref.listen<SentenceListState>(sentenceListProvider, (previous, next) {
      _onSentenceListChanged(previous, next);
    });

    // 监听收藏夹集合变化（加/移句子、拖拽排序、改名、删除夹）
    // 仅在播放源为收藏夹时需要重新定位索引，见 _onFoldersChanged
    ref.listen<FoldersState>(favoritesProvider, (previous, next) {
      onFoldersChanged(next);
    });

    // 监听设置变化，实时应用倍速
    ref.listen<SettingsState>(settingsProvider, (previous, next) {
      if (previous?.speed != next.speed) {
        _player.setSpeed(next.speed);
      }
      // 播放模式改变：若离开"暂停后延时"模式，取消待触发的自动下一句定时器
      if (previous?.playMode != next.playMode &&
          next.playMode != PlayMode.pauseThenNext) {
        _cancelNextDelayTimer();
      }
    });

    // 应用初始倍速
    final initialSpeed = ref.read(settingsProvider).speed;
    _player.setSpeed(initialSpeed);

    // 资源清理
    ref.onDispose(() {
      _cancelNextDelayTimer();
      _positionSub?.cancel();
      _durationSub?.cancel();
      _playingSub?.cancel();
      _processingStateSub?.cancel();
      _player.dispose();
    });

    return AudioPlayerState.initial();
  }

  /// 获取当前播放列表
  ///
  /// 这是播放导航的唯一数据来源：
  /// - [PlaylistSource.all]：全量句子的排序列表
  /// - [PlaylistSource.folder]：某个收藏夹内的有序句子（`folderSentencesProvider`，
  ///   与收藏夹详情页完全同一份列表，已过滤失效 ID）
  ///
  /// [playIndex] / [playNext] / [playPrevious] / [_onAudioComplete]
  /// 必须经由此方法取列表，不得直接读取 `sortedSentences`。
  List<Sentence> _currentPlaylist() {
    switch (state.playlistSource) {
      case PlaylistSource.all:
        return ref.read(sentenceListProvider).sortedSentences;
      case PlaylistSource.folder:
        return ref.read(
          folderSentencesProvider(
            state.currentFolderId ?? FoldersState.defaultFolderId,
          ),
        );
    }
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
    // 仅当播放源为全量列表时才需要处理；收藏源下的索引由
    // _onFoldersChanged 负责，二者互不干扰。
    if (state.playlistSource == PlaylistSource.all &&
        state.currentSentence != null &&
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

  /// 收藏夹集合变化时重新定位当前播放索引
  ///
  /// 触发场景：句子加入/移出收藏夹、夹内拖拽排序、一键重排、删除夹。
  ///
  /// 处理策略（与 v2 的「取消收藏不打断」语义完全一致）：
  /// 1. 播放源不是收藏夹时直接忽略（全量列表不受收藏变化影响）。
  /// 2. 正在播放的收藏夹被删除：回落到默认夹，**不打断当前播放**；
  ///    若默认夹也不存在则保持原值（后续上一句/下一句越界即不播）。
  /// 3. 当前句仍在播放列表中：按 `blueBookOrder` 重新定位索引。
  ///    这一步很关键 —— 若移出的是当前句之前的某一句、或在前面拖入新句，
  ///    不重定位会导致「下一句」跳过一句。
  /// 4. 当前句已被移出列表：**保持 currentIndex 不动，不打断播放**，
  ///    让这一句正常播完；之后按最新列表计算上一句/下一句，越界即不播。
  ///
  /// 生产路径由 `build()` 中的 `ref.listen(favoritesProvider)` 触发；
  /// 公开为方法是为了让测试能在不创建真实播放器的前提下直接验证重定位逻辑。
  void onFoldersChanged(FoldersState next) {
    if (state.playlistSource != PlaylistSource.folder) return;

    final currentFolderId =
        state.currentFolderId ?? FoldersState.defaultFolderId;
    if (next.folderOf(currentFolderId) == null) {
      // 夹被删除：回落默认夹（默认夹被删光则保持原值，避免索引语义漂移）
      final fallback = next.folderOf(FoldersState.defaultFolderId) == null
          ? currentFolderId
          : FoldersState.defaultFolderId;
      state = state.copyWith(currentFolderId: fallback);
    }

    if (state.currentSentence == null) return;
    final playlist = _currentPlaylist();
    final newIndex = playlist.indexWhere(
      (sentence) =>
          sentence.blueBookOrder == state.currentSentence!.blueBookOrder,
    );
    // newIndex == -1 属于策略 4，保持现状不动
    if (newIndex != -1 && newIndex != state.currentIndex) {
      state = state.copyWith(currentIndex: newIndex);
    }
  }

  /// 播放指定索引的句子
  ///
  /// [index] 为句子在【当前播放列表】中的位置。
  /// [source] 用于切换播放列表来源（从收藏夹进入播放页时必须传
  /// [PlaylistSource.folder]），不传则沿用当前来源。
  /// [folderId] 为收藏夹 ID（仅 [source] == [PlaylistSource.folder] 时有效，
  /// 缺省回落默认夹）。
  Future<void> playIndex(
    int index, {
    PlaylistSource? source,
    String? folderId,
  }) async {
    // 任何手动切句都取消待触发的「延时自动下一句」定时器
    _cancelNextDelayTimer();

    // 关键顺序：先切播放源 + 收藏夹，再取列表，保证 index 与列表口径一致
    // （否则从夹 A 进播放页、刚切到夹 B 时会用 A 的索引播 B 的句子）
    final nextSource = source ?? state.playlistSource;
    final nextFolderId = nextSource == PlaylistSource.folder
        ? (folderId ?? state.currentFolderId ?? FoldersState.defaultFolderId)
        : null;
    if (nextSource != state.playlistSource ||
        nextFolderId != state.currentFolderId) {
      state = state.copyWith(
        playlistSource: nextSource,
        currentFolderId: nextFolderId,
        clearFolderId: nextSource != PlaylistSource.folder,
      );
    }

    final playlist = _currentPlaylist();
    if (index < 0 || index >= playlist.length) return;

    final sentence = playlist[index];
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

    // 同步到系统媒体会话（OPPO 流体云 / VIVO 原子通知 / 小米超级岛 / 华为实况窗），
    // 切后台播放时即以"灵动岛"胶囊展示当前句子与播放控制。
    audioPlayerHandler?.setMediaItemInfo(
      id: sentence.audioAssetPath,
      title: sentence.englishText,
      artist: '阿思ICAO助手',
      album: sentence.levelLabel,
      // 灵动岛胶囊左侧图标：软件 logo（main 启动时提取到临时文件）。
      artUri: appLogoArtUri,
    );

    // 锁定位置：setAsset 期间底层可能发出旧进度，抑制可避免切换上下句时的
    // "跳/闪动"。加载完成后延迟解除，待音频真正走位。
    _holdPosition = true;
    _completed = false;

    // 持久化当前索引（仅全量列表来源）
    // 收藏夹索引是「收藏列表内位置」，下次启动时按全量列表恢复会指向错误句子，
    // 且收藏内容可能已变化，因此收藏源下不写入该键，保留上一次的全量列表位置。
    if (state.playlistSource == PlaylistSource.all) {
      _saveIndex(index);
    }

    try {
      await _player.setAsset(sentence.audioAssetPath);
      // setAsset 完成后即可拿到真实时长，推送给灵动岛胶囊显示总时长。
      audioPlayerHandler?.setMediaDuration(_player.duration);
      // 确保倍速正确
      final speed = ref.read(settingsProvider).speed;
      await _player.setSpeed(speed);
      // isLoading 由 processingState 监听器自动管理
      // 启动播放。
      // 关键修复：此前用 `await _player.play()`，而 just_audio 0.9.46 在部分 ROM
      // 上因音频会话激活失败分支 playCompleter 永不 complete，导致 play() 永不返回，
      // 后续「延迟解除 _holdPosition」永不执行 → 进度条卡死（但音频照常播放）。
      // 改为不阻塞启动（unawaited）+ 独立延迟解锁：无论 play() 是否返回，
      // 150ms 后都解除位置锁定，进度条恢复实时更新。
      unawaited(_player.play().catchError((_) {
        _holdPosition = false;
        state = state.copyWith(isLoading: false, isPlaying: false);
      }));
    } catch (e) {
      _holdPosition = false;
      state = state.copyWith(isLoading: false, isPlaying: false);
    }

    // 无论 play() 是否返回，150ms 后解除位置锁定，覆盖 setAsset/play 的异步窗口。
    Future.delayed(const Duration(milliseconds: 150), () {
      _holdPosition = false;
      // 播放真正开始后，主动同步 isPlaying，避免按钮短暂显示错误图标
      if (state.isPlaying != _player.playing) {
        state = state.copyWith(isPlaying: _player.playing);
      }
    });
  }

  /// 切换播放/暂停
  Future<void> togglePlayPause() async {
    if (state.currentSentence == null) return;
    // 手动播放/暂停打断「延时自动下一句」等待
    _cancelNextDelayTimer();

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
      _completed = false;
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
  /// 基于【当前播放列表】计算，到达最后一句时无反应（不循环）。
  Future<void> playNext() async {
    if (state.currentIndex == null) return;
    final nextIndex = state.currentIndex! + 1;
    final playlist = _currentPlaylist();
    if (nextIndex >= playlist.length) return;
    await playIndex(nextIndex);
  }

  /// 播放上一句
  ///
  /// 基于【当前播放列表】计算，到达第一句时无反应（不循环）。
  Future<void> playPrevious() async {
    if (state.currentIndex == null) return;
    final prevIndex = state.currentIndex! - 1;
    if (prevIndex < 0) return;
    await playIndex(prevIndex);
  }

  /// 标记开始拖动进度条（抑制 positionStream 更新，避免滑块与手指争抢）
  void setDragging(bool dragging) {
    _isDragging = dragging;
  }

  /// 拖动过程中实时预览位置（仅更新 UI，不真正 seek，避免拖动时卡顿/杂音）
  void updateSeekPreview(Duration position) {
    _isDragging = true;
    _completed = false;
    if (state.position != position) {
      state = state.copyWith(position: position);
    }
  }

  /// 提交拖动结果（松手时真正跳转，并尽量保持用户期望的播放/暂停状态）
  Future<void> commitSeek(Duration position) async {
    _cancelNextDelayTimer();
    _isDragging = false;
    _completed = false;
    final wasPlaying = _player.playing;
    await _player.seek(position);
    // just_audio 在 completed 状态下 seek 会自动恢复播放：
    // 用户原本暂停则保持暂停；原本播放则保持播放（防"拖动自动播放/暂停"）。
    if (!wasPlaying && _player.playing) {
      await _player.pause();
    } else if (wasPlaying && !_player.playing) {
      await _player.play();
    }
    if (state.position != position) {
      state = state.copyWith(position: position);
    }
  }

  /// 停止播放并重置到开头
  ///
  /// 暂停当前播放并将播放位置重置到开头，用于离开详情页时停止播放。
  Future<void> stop() async {
    _cancelNextDelayTimer();
    _holdPosition = false;
    _isDragging = false;
    _completed = false;
    await _player.pause();
    await _player.seek(Duration.zero);
    state = state.copyWith(isPlaying: false, position: Duration.zero);
  }

  /// 取消「延时自动下一句」定时器（若存在）。
  ///
  /// 在手动干预（播放/暂停/跳转/上下句）与播放模式切换时调用，
  /// 防止延迟到点后自动跳到下一句，打断用户当前操作。
  void _cancelNextDelayTimer() {
    _nextDelayTimer?.cancel();
    _nextDelayTimer = null;
  }

  /// 音频播放完成处理
  ///
  /// 根据当前播放模式执行不同逻辑：
  /// - autoNext: 自动播放下一句
  /// - loopCurrent: 从头重新播放当前句
  /// - pauseAfter: 停止播放并显示播放按钮
  /// - pauseThenNext: 暂停后等待 [SettingsState.pauseThenNextDelay] 秒再自动下一句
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
      case PlayMode.pauseThenNext:
        // 暂停后延时自动下一句：当前已是暂停态（completed 监听已置 isPlaying=false），
        // 启动定时器，等待 [pauseThenNextDelay] 秒后再自动播放下一句。
        // 先取消可能残留的定时器，避免重复注册。
        final delay = ref.read(settingsProvider).pauseThenNextDelay;
        _cancelNextDelayTimer();
        _nextDelayTimer = Timer(Duration(seconds: delay), () {
          _nextDelayTimer = null;
          // ignore: unawaited_futures
          playNext();
        });
    }
  }
}

/// 音频播放器 Provider（不使用 autoDispose，保持播放状态）
final audioPlayerProvider =
    NotifierProvider<AudioPlayerNotifier, AudioPlayerState>(AudioPlayerNotifier.new);
