import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/providers/audio_player_provider.dart';
import 'package:icao_assistant/providers/stats_provider.dart';
import 'package:icao_assistant/services/stats_collector.dart';
import 'package:icao_assistant/services/stats_store.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 学习行为采集器测试（R-11 / PRD §6.1 §6.2）
///
/// 采集器只读订阅**原生** `positionStream` / `processingStateStream`，
/// 因此这里用可控的 [_FakePlayer] 逐 Tick 推位置（200ms 一档，贴近真实采样率）。
///
/// 关键前提：墙钟时长取 `DateTime.now()` 差值，无法用 fake_async 加速
/// （采集器内部用真实时钟），故每个用例消耗真实毫秒，单例约 2~5 秒。
///
/// 覆盖：
/// - 同一句连播两轮 → 单句计次 +2（会话边界③「位置回零」）
/// - 只播 1.8s（< T=2s）就切走 → 不计次，且会话累计清零
/// - 暂停后继续同一句 → 会话不重置，仍只 +1
/// - seek 跳变（Δpos > 1500ms）不计入时长
/// - attach() 幂等：重复调用不会重复订阅（时长不翻倍）
/// - statsCollectorProvider 只创建一个采集器，容器释放后订阅取消
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('同一句连播两轮 → 单句计次 +2', () async {
    final store = StatsStore();
    await store.load();
    final player = _FakePlayer();
    addTearDown(player.dispose);
    var state = _playingState(_sentence10);
    final collector = _buildCollector(store, player, () => state);
    addTearDown(collector.dispose);
    collector.attach();
    collector.onSentenceChanged();

    await _advance(player, fromMs: 0, totalMs: 2200);
    expect(store.sentence(10)?.playCount, 1, reason: 'T=2s，播满 2s 应计 1 次');

    // 第一轮自然播完
    state = state.copyWith(isPlaying: false);
    player.emitProcessing(ProcessingState.completed);
    await _settle();
    expect(store.sentence(10)?.playCount, 1, reason: '完成态本身不应再加计次');

    // loopCurrent 第二轮：位置回零（≤300ms 且上次 ≥1000ms）→ 新会话
    state = state.copyWith(isPlaying: true);
    player.emitPosition(0);
    await _settle();
    await _advance(player, fromMs: 0, totalMs: 2200);

    expect(store.sentence(10)?.playCount, 2, reason: '第二轮同样应计次');
    // 单句累计与当日句次恒等
    final daily = store.days.values.single;
    expect(daily.sentenceCount, 2);
    expect(daily.sentenceCounts[10], 2);
  });

  test('只播 1.8 秒就切走（不足 T=2s）→ 不计次，会话累计清零', () async {
    final store = StatsStore();
    await store.load();
    final player = _FakePlayer();
    addTearDown(player.dispose);
    var state = _playingState(_sentence10);
    final collector = _buildCollector(store, player, () => state);
    addTearDown(collector.dispose);
    collector.attach();
    collector.onSentenceChanged();

    await _advance(player, fromMs: 0, totalMs: 1800);
    expect(store.sentence(10), isNull, reason: '1.8s < 2s 不应计次');

    // 切到下一句（provider 通过 currentSentence 变化通知采集器）
    state = state.copyWith(
      currentSentence: _sentence20,
      currentIndex: 1,
      position: Duration.zero,
    );
    collector.onSentenceChanged();
    player.emitPosition(0);
    await _settle();

    await _advance(player, fromMs: 0, totalMs: 2200);

    expect(store.sentence(10), isNull, reason: '上一句的未达标累计必须清零');
    expect(store.sentence(20)?.playCount, 1);
  });

  test('暂停后继续同一句 → 会话不重置，仍只 +1', () async {
    final store = StatsStore();
    await store.load();
    final player = _FakePlayer();
    addTearDown(player.dispose);
    var state = _playingState(_sentence10);
    final collector = _buildCollector(store, player, () => state);
    addTearDown(collector.dispose);
    collector.attach();
    collector.onSentenceChanged();

    await _advance(player, fromMs: 0, totalMs: 2200);
    expect(store.sentence(10)?.playCount, 1);

    // 暂停 600ms（位置不动）
    state = state.copyWith(isPlaying: false);
    for (var index = 0; index < 3; index++) {
      await Future<void>.delayed(const Duration(milliseconds: 210));
      player.emitPosition(2200);
      await _settle();
    }
    // 继续播放同一句
    state = state.copyWith(isPlaying: true);
    await _advance(player, fromMs: 2200, totalMs: 1200);

    expect(store.sentence(10)?.playCount, 1, reason: '会话内最多 +1');
    expect(
      _totalSeconds(store),
      greaterThanOrEqualTo(3),
      reason: '暂停期间不计时，继续播放仍要累计时长',
    );
  });

  test('seek 跳变（Δpos > 1500ms）不计入听力时长', () async {
    final store = StatsStore();
    await store.load();
    final player = _FakePlayer();
    addTearDown(player.dispose);
    var state = _playingState(_sentence10);
    final collector = _buildCollector(store, player, () => state);
    addTearDown(collector.dispose);
    collector.attach();
    collector.onSentenceChanged();

    await _advance(player, fromMs: 0, totalMs: 1000);
    final before = _totalSeconds(store);

    await Future<void>.delayed(const Duration(milliseconds: 210));
    player.emitPosition(6100); // 向前拖 5.1 秒
    await _settle();

    expect(_totalSeconds(store), before, reason: '拖动跳变段应被丢弃');
  });

  test('attach() 幂等，重复调用不重复订阅', () async {
    final store = StatsStore();
    await store.load();
    final player = _FakePlayer();
    addTearDown(player.dispose);
    final state = _playingState(_sentence10);

    // 同一实例 attach() 两次：第二次必须直接返回，否则旧订阅仍在，
    // 两条回调同时累加同一段位置增量 → 时长翻倍（QA P2）。
    final collector = _buildCollector(store, player, () => state);
    addTearDown(collector.dispose);
    collector.attach();
    collector.attach();
    collector.onSentenceChanged();

    await _advance(player, fromMs: 0, totalMs: 1000);

    expect(
      _totalSeconds(store),
      1,
      reason: '1 秒位置样本只应落 1 秒；若得到 2 秒说明重复订阅未被拦住',
    );
  });

  test('statsCollectorProvider 只创建一个采集器，容器释放后停止采集', () async {
    final player = _FakePlayer();
    addTearDown(player.dispose);
    final container = ProviderContainer(
      overrides: <Override>[
        audioPlayerProvider.overrideWith(() => _FakeAudioNotifier(player)),
      ],
    );
    var disposed = false;
    try {
      final store = container.read(statsStoreProvider);
      await store.load();

      // 模拟 main.dart 预热 + 页面 watch 同时读同一个 Provider
      final first = container.read(statsCollectorProvider);
      final second = container.read(statsCollectorProvider);
      expect(identical(first, second), isTrue, reason: '必须复用同一实例');

      await _advance(player, fromMs: 0, totalMs: 1000);
      expect(
        _totalSeconds(store),
        1,
        reason: '若 Provider 创建了两个采集器，这里会得到 2 秒',
      );

      // 进入后台：onLifecyclePaused 必须【立即】落盘（不看 5 秒节流）
      final today = DateTime.now();
      final date = '${today.year.toString().padLeft(4, '0')}-'
          '${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(AppConstants.statsDayKey(date)),
        isNull,
        reason: '前台采样期间仍处于节流窗口，尚未写盘',
      );
      await container.read(statsCollectorProvider).onLifecyclePaused();
      expect(
        prefs.getString(AppConstants.statsDayKey(date)),
        isNotNull,
        reason: '切后台必须立即落盘，否则被杀进程会丢数据',
      );
      // 让 onFlushed 触发的 statsProvider 异步读盘跑完再释放容器
      // （StatsNotifier.reloadFromDisk 是 unawaited 的，见报告 P2 观察项）
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final beforeDispose = _totalSeconds(store);
      container.dispose();
      disposed = true;

      await _advance(player, fromMs: 1000, totalMs: 1000);
      expect(
        _totalSeconds(store),
        beforeDispose,
        reason: 'ref.onDispose(collector.dispose) 必须取消原生流订阅',
      );
    } finally {
      if (!disposed) container.dispose();
    }
  });
}

StatsCollector _buildCollector(
  StatsStore store,
  _FakePlayer player,
  AudioPlayerState Function() playerState,
) {
  return StatsCollector(
    store: store,
    player: () => player,
    playerState: playerState,
    speed: () => 1.0,
    onFlushed: () {},
  );
}

/// 逐 Tick 推进位置流（每档 200ms，贴近 just_audio 的真实采样间隔）
Future<void> _advance(
  _FakePlayer player, {
  required int fromMs,
  required int totalMs,
  int stepMs = 200,
}) async {
  var position = fromMs;
  final steps = totalMs ~/ stepMs;
  for (var index = 0; index < steps; index++) {
    await Future<void>.delayed(const Duration(milliseconds: 205));
    position += stepMs;
    player.emitPosition(position);
    await _settle();
  }
}

/// 让流事件在同一事件循环里被处理完
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 8));

int _totalSeconds(StatsStore store) => store.days.values
    .fold<int>(0, (sum, daily) => sum + daily.listeningSeconds);

AudioPlayerState _playingState(Sentence sentence) => AudioPlayerState(
      currentSentence: sentence,
      currentIndex: 0,
      isPlaying: true,
      duration: const Duration(milliseconds: 3600), // T = clamp(1.8s,2s,5s) = 2s
    );

const Sentence _sentence10 = Sentence(
  blueBookOrder: 10,
  levelOrder: 300,
  level: 4,
  englishText: 'Alpha sentence.',
  chineseText: '句子甲',
);

const Sentence _sentence20 = Sentence(
  blueBookOrder: 20,
  levelOrder: 100,
  level: 2,
  englishText: 'Bravo sentence.',
  chineseText: '句子乙',
);

/// 可控播放器：只暴露采集器实际用到的两条原生流，其余保持父类行为
class _FakePlayer extends AudioPlayer {
  final StreamController<Duration> _positions =
      StreamController<Duration>.broadcast();
  final StreamController<ProcessingState> _processingStates =
      StreamController<ProcessingState>.broadcast();

  @override
  Stream<Duration> get positionStream => _positions.stream;

  @override
  Stream<ProcessingState> get processingStateStream =>
      _processingStates.stream;

  void emitPosition(int ms) {
    if (!_positions.isClosed) _positions.add(Duration(milliseconds: ms));
  }

  void emitProcessing(ProcessingState value) {
    if (!_processingStates.isClosed) _processingStates.add(value);
  }

  @override
  Future<void> dispose() async {
    await _positions.close();
    await _processingStates.close();
    await super.dispose();
  }
}

/// 假播放器状态机：不创建真实 AudioPlayer，只提供共享实例与固定状态
class _FakeAudioNotifier extends AudioPlayerNotifier {
  _FakeAudioNotifier(this._fakePlayer);

  final AudioPlayer _fakePlayer;

  @override
  AudioPlayer get player => _fakePlayer;

  @override
  AudioPlayerState build() => _playingState(_sentence10);
}
