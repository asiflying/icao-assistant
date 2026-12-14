import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/providers/audio_player_provider.dart';
import 'package:icao_assistant/providers/folders_provider.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 播放导航边界测试（上一句 / 下一句 不循环）
///
/// 覆盖验收点 ⑥：收藏夹内播放到首/末句时「上一句/下一句」无反应（不循环）。
/// 索引口径绑定 `(playlistSource, currentFolderId)`，因此测试里必须同时给出
/// 两者，否则 `_currentPlaylist()` 会取到错误列表。
///
/// 说明：这里只覆盖导航与重定位分支，不会真正创建 AudioPlayer，
/// 因此不触发任何音频插件调用。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('夹内播放到最后一句时 playNext 不应越界也不应循环', () async {
    _seedFolder(<int>[10, 20, 30]);
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 2,
        currentSentence: _sentence30,
        playlistSource: PlaylistSource.folder,
        currentFolderId: 'default',
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    expect(
      container.read(folderSentencesProvider(FoldersState.defaultFolderId)),
      hasLength(3),
    );

    await container.read(audioPlayerProvider.notifier).playNext();

    expect(container.read(audioPlayerProvider).currentIndex, 2);
    expect(
      container.read(audioPlayerProvider).playlistSource,
      PlaylistSource.folder,
    );
  });

  test('夹内播放到第一句时 playPrevious 不应越界也不应循环', () async {
    _seedFolder(<int>[10, 20, 30]);
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 0,
        currentSentence: _sentence10,
        playlistSource: PlaylistSource.folder,
        currentFolderId: 'default',
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    await container.read(audioPlayerProvider.notifier).playPrevious();

    expect(container.read(audioPlayerProvider).currentIndex, 0);
  });

  test('夹内顺序决定边界：自定义顺序 [30,10] 时索引 1 已是最后一句', () async {
    _seedFolder(<int>[30, 10]);
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 1,
        currentSentence: _sentence10,
        playlistSource: PlaylistSource.folder,
        currentFolderId: 'default',
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    // 前置校验：夹内只有 2 条，且与全量列表（3 条）长度不同
    expect(
      container.read(folderSentencesProvider(FoldersState.defaultFolderId)),
      hasLength(2),
    );
    expect(container.read(sentenceListProvider).sortedSentences, hasLength(3));

    await container.read(audioPlayerProvider.notifier).playNext();

    expect(container.read(audioPlayerProvider).currentIndex, 1);
  });

  test('全量源下播放到最后一句时 playNext 不应越界', () async {
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 2,
        currentSentence: _sentence30,
        playlistSource: PlaylistSource.all,
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    await container.read(audioPlayerProvider.notifier).playNext();

    expect(container.read(audioPlayerProvider).currentIndex, 2);
  });

  test('currentIndex 为 null 时 playNext / playPrevious 应直接返回', () async {
    final container = _createContainer(const AudioPlayerState());
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    final notifier = container.read(audioPlayerProvider.notifier);
    await notifier.playNext();
    await notifier.playPrevious();

    expect(container.read(audioPlayerProvider).currentIndex, isNull);
  });

  test('夹内容变化后当前句仍在新列表时，索引按 blueBookOrder 重定位', () async {
    _seedFolder(<int>[10, 20, 30]);
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 2,
        currentSentence: _sentence30,
        playlistSource: PlaylistSource.folder,
        currentFolderId: 'default',
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    // 移出当前句之前的 10 → 30 的索引应从 2 变 1（否则「下一句」会跳过一句）
    await container
        .read(favoritesProvider.notifier)
        .removeSentence(FoldersState.defaultFolderId, 10);

    // 生产路径由 build() 里的 ref.listen(favoritesProvider) 触发；
    // 假播放器跳过了 build 的订阅，因此这里直接调用同名的公开钩子
    container.read(audioPlayerProvider.notifier).onFoldersChanged(
          container.read(favoritesProvider),
        );

    expect(container.read(audioPlayerProvider).currentIndex, 1);
  });
}

/// 直接写入新键（绕开迁移流程，测试聚焦播放导航语义）
void _seedFolder(List<int> sentenceIds) {
  SharedPreferences.setMockInitialValues(<String, Object>{
    AppConstants.keyFavoriteFolders: jsonEncode(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': FoldersState.defaultFolderId,
        'name': '我的收藏',
        'sentenceIds': sentenceIds,
        'createdAt': 0,
      },
    ]),
    AppConstants.keyFavoritesMigrated: true,
  });
}

/// 等待 FoldersNotifier 内部的异步加载完成
Future<void> _waitForFoldersLoad(ProviderContainer container) async {
  container.read(favoritesProvider);
  for (var attempt = 0; attempt < 50; attempt++) {
    if (container.read(favoritesProvider).isLoaded) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// 测试句子：小蓝本顺序 10/20/30，等级顺序 20(100)/30(200)/10(300)
const Sentence _sentence10 = Sentence(
  blueBookOrder: 10,
  levelOrder: 300,
  level: 4,
  englishText: 'Alpha sentence.',
  chineseText: '句子甲',
);

const Sentence _sentence30 = Sentence(
  blueBookOrder: 30,
  levelOrder: 200,
  level: 3,
  englishText: 'Charlie sentence.',
  chineseText: '句子丙',
);

const List<Sentence> _testSentences = <Sentence>[
  _sentence10,
  Sentence(
    blueBookOrder: 20,
    levelOrder: 100,
    level: 2,
    englishText: 'Bravo sentence.',
    chineseText: '句子乙',
  ),
  _sentence30,
];

ProviderContainer _createContainer(AudioPlayerState initialState) {
  return ProviderContainer(
    overrides: [
      sentenceListProvider.overrideWith(
        () => _FakeSentenceListNotifier(_testSentences),
      ),
      audioPlayerProvider.overrideWith(
        () => _FakeAudioPlayerNotifier(initialState),
      ),
    ],
  );
}

/// 直接提供句子数据的假 Notifier，避免测试依赖 assets 加载
class _FakeSentenceListNotifier extends SentenceListNotifier {
  _FakeSentenceListNotifier(this._sentences);

  final List<Sentence> _sentences;

  @override
  SentenceListState build() {
    return SentenceListState(
      sentences: _sentences,
      sortedSentences: _sentences,
      isLoading: false,
      sortMode: SortMode.blueBook,
    );
  }
}

/// 使用预设状态的假播放器：不创建真实 AudioPlayer，
/// 仅用于验证播放导航的边界判断逻辑
class _FakeAudioPlayerNotifier extends AudioPlayerNotifier {
  _FakeAudioPlayerNotifier(this._initialState);

  final AudioPlayerState _initialState;

  @override
  AudioPlayerState build() => _initialState;
}
