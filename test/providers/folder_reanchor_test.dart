import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/providers/audio_player_provider.dart';
import 'package:icao_assistant/providers/folders_provider.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 收藏夹内容变化后的播放索引重锚（R-03 / PRD §6.4）
///
/// 已有 `audio_player_navigation_test.dart` 覆盖「越界不循环」与
/// 「移出当前句之前的句子 → 索引 -1」。这里补齐三个高发缺陷：
/// 1. 夹内拖拽排序后当前句索引必须重锚，否则「下一句」会跳句/重播
/// 2. 当前句被移出夹时不得打断播放（索引保持原值）
/// 3. 正在播放的夹被删除时回落到默认夹；默认夹也没了则保持原值不漂移
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('拖拽排序后当前句索引按 blueBookOrder 重锚，下一句不跳句', () async {
    _seedFolders(<String, List<int>>{
      FoldersState.defaultFolderId: <int>[10, 20, 30],
    });
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 2,
        currentSentence: _sentence30,
        playlistSource: PlaylistSource.folder,
        currentFolderId: FoldersState.defaultFolderId,
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    final notifier = container.read(favoritesProvider.notifier);
    // [10,20,30] → 把 10 拖到末尾 → [20,30,10]：当前句 30 的索引 2 → 1
    await notifier.reorder(FoldersState.defaultFolderId, 0, 2);
    container.read(audioPlayerProvider.notifier).onFoldersChanged(
          container.read(favoritesProvider),
        );

    final state = container.read(audioPlayerProvider);
    expect(state.currentIndex, 1, reason: '不重锚会导致「下一句」跳过 10');
    expect(state.currentSentence?.blueBookOrder, 30, reason: '不打断当前播放');

    // 重锚后「下一句」应正好是 10（索引 2）
    await container.read(audioPlayerProvider.notifier).playNext();
    expect(
      (container.read(audioPlayerProvider.notifier) as _FakeAudioPlayerNotifier)
          .lastPlayedIndex,
      2,
    );
  });

  test('取消收藏当前句之后的句子：当前索引不变，下一句顺延正确', () async {
    _seedFolders(<String, List<int>>{
      FoldersState.defaultFolderId: <int>[10, 20, 30],
    });
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 0,
        currentSentence: _sentence10,
        playlistSource: PlaylistSource.folder,
        currentFolderId: FoldersState.defaultFolderId,
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    await container
        .read(favoritesProvider.notifier)
        .removeSentence(FoldersState.defaultFolderId, 20);
    container.read(audioPlayerProvider.notifier).onFoldersChanged(
          container.read(favoritesProvider),
        );

    expect(container.read(audioPlayerProvider).currentIndex, 0);
    await container.read(audioPlayerProvider.notifier).playNext();
    expect(
      (container.read(audioPlayerProvider.notifier) as _FakeAudioPlayerNotifier)
          .lastPlayedIndex,
      1,
      reason: '列表变为 [10,30]，下一句应是 30',
    );
  });

  test('当前句被移出夹时不打断播放：索引保持，越界即停', () async {
    _seedFolders(<String, List<int>>{
      FoldersState.defaultFolderId: <int>[10, 20, 30],
    });
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 1,
        currentSentence: _sentence20,
        playlistSource: PlaylistSource.folder,
        currentFolderId: FoldersState.defaultFolderId,
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    await container
        .read(favoritesProvider.notifier)
        .removeSentence(FoldersState.defaultFolderId, 20);
    container.read(audioPlayerProvider.notifier).onFoldersChanged(
          container.read(favoritesProvider),
        );

    final state = container.read(audioPlayerProvider);
    expect(state.currentIndex, 1, reason: '不得为了修正索引而跳过当前句');
    expect(state.currentSentence?.blueBookOrder, 20, reason: '这一句要正常播完');

    // 列表已是 [10,30]，索引 1 指向 30；再播下一句（2）应越界无反应
    final notifier =
        container.read(audioPlayerProvider.notifier) as _FakeAudioPlayerNotifier;
    await notifier.playNext();
    expect(
      notifier.lastPlayedIndex,
      isNull,
      reason: '索引越界应直接返回，不能跳到别的句子',
    );
  });

  test('正在播放的收藏夹被删除 → 回落默认夹且不打断播放', () async {
    _seedFolders(<String, List<int>>{
      'f9': <int>[10, 20],
      FoldersState.defaultFolderId: <int>[],
    });
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 0,
        currentSentence: _sentence10,
        playlistSource: PlaylistSource.folder,
        currentFolderId: 'f9',
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    await container.read(favoritesProvider.notifier).remove('f9');
    container.read(audioPlayerProvider.notifier).onFoldersChanged(
          container.read(favoritesProvider),
        );

    final state = container.read(audioPlayerProvider);
    expect(state.currentFolderId, FoldersState.defaultFolderId);
    expect(state.currentSentence?.blueBookOrder, 10, reason: '不打断播放');
  });

  test('默认夹也被删光时保持原夹 id（不漂移到不存在的夹）', () async {
    _seedFolders(<String, List<int>>{
      'f9': <int>[10, 20],
      FoldersState.defaultFolderId: <int>[],
    });
    final container = _createContainer(
      const AudioPlayerState(
        currentIndex: 0,
        currentSentence: _sentence10,
        playlistSource: PlaylistSource.folder,
        currentFolderId: 'f9',
      ),
    );
    addTearDown(container.dispose);
    await _waitForFoldersLoad(container);

    final notifier = container.read(favoritesProvider.notifier);
    await notifier.remove('f9');
    await notifier.remove(FoldersState.defaultFolderId);
    container.read(audioPlayerProvider.notifier).onFoldersChanged(
          container.read(favoritesProvider),
        );

    final state = container.read(audioPlayerProvider);
    expect(state.currentFolderId, 'f9', reason: '无可回落目标时保持原值，避免索引语义漂移');
    expect(state.currentSentence?.blueBookOrder, 10);
  });
}

void _seedFolders(Map<String, List<int>> folders) {
  SharedPreferences.setMockInitialValues(<String, Object>{
    AppConstants.keyFavoriteFolders: jsonEncode(
      folders.entries
          .map(
            (entry) => <String, dynamic>{
              'id': entry.key,
              'name': entry.key == FoldersState.defaultFolderId ? '我的收藏' : entry.key,
              'sentenceIds': entry.value,
              'createdAt': 0,
            },
          )
          .toList(),
    ),
    AppConstants.keyFavoritesMigrated: true,
  });
}

Future<void> _waitForFoldersLoad(ProviderContainer container) async {
  container.read(favoritesProvider);
  for (var attempt = 0; attempt < 50; attempt++) {
    if (container.read(favoritesProvider).isLoaded) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

ProviderContainer _createContainer(AudioPlayerState initialState) {
  return ProviderContainer(
    overrides: <Override>[
      sentenceListProvider.overrideWith(
        () => _FakeSentenceListNotifier(_testSentences),
      ),
      audioPlayerProvider.overrideWith(
        () => _FakeAudioPlayerNotifier(initialState),
      ),
    ],
  );
}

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

const Sentence _sentence30 = Sentence(
  blueBookOrder: 30,
  levelOrder: 200,
  level: 3,
  englishText: 'Charlie sentence.',
  chineseText: '句子丙',
);

const List<Sentence> _testSentences = <Sentence>[
  _sentence10,
  _sentence20,
  _sentence30,
];

class _FakeSentenceListNotifier extends SentenceListNotifier {
  _FakeSentenceListNotifier(this._sentences);

  final List<Sentence> _sentences;

  @override
  SentenceListState build() => SentenceListState(
        sentences: _sentences,
        sortedSentences: _sentences,
        isLoading: false,
        sortMode: SortMode.blueBook,
      );
}

/// 假播放器：只记录「要播哪个索引」，不触碰真实 AudioPlayer
class _FakeAudioPlayerNotifier extends AudioPlayerNotifier {
  _FakeAudioPlayerNotifier(this._initialState);

  final AudioPlayerState _initialState;

  int? lastPlayedIndex;

  @override
  AudioPlayerState build() => _initialState;

  @override
  Future<void> playIndex(
    int index, {
    PlaylistSource? source,
    String? folderId,
  }) async {
    lastPlayedIndex = index;
    state = state.copyWith(currentIndex: index);
  }
}
