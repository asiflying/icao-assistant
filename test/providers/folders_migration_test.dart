import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/data/repositories/sentence_repository.dart';
import 'package:icao_assistant/providers/folders_provider.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 旧数据迁移的顺序口径与失败重试（PRD §7.1 A3）
///
/// 已有 `folders_provider_test.dart` 覆盖了「小蓝本升序 / 幂等 / 坏 JSON」，
/// 这里补两块最容易漏的：
/// 1. `favorites_sort_mode = level` 时必须按 `levelOrder` 升序（而不是编号升序）
/// 2. 句子数据读取失败时**不得**写迁移标志与新键（下次启动重试），
///    否则会用「错误的顺序」固化下来且永不纠正
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('旧排序模式为 level 时按 levelOrder 升序生成「我的收藏」', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteIds: '[10,30,20]',
      AppConstants.keyFavoritesSortMode: 'level',
    });

    final container = _createContainer(repository: _WorkingRepository());
    addTearDown(container.dispose);
    await _waitForLoad(container);

    // 等级顺序：20(levelOrder=100) → 30(200) → 10(300)
    expect(
      container.read(favoritesProvider).folders.single.sentenceIds,
      <int>[20, 30, 10],
    );

    // 迁移完成才写标志
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AppConstants.keyFavoritesMigrated), isTrue);
    // 旧键保留（降级回滚依赖）
    expect(prefs.getString(AppConstants.keyFavoriteIds), '[10,30,20]');
  });

  test('句子数据读取失败时延后迁移：不写新键、不写标志，下次启动重试成功', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteIds: '[10,30,20]',
      AppConstants.keyFavoritesSortMode: 'level',
    });

    final broken = _createContainer(repository: _BrokenRepository());
    addTearDown(broken.dispose);
    await _waitForLoad(broken);

    // 本次进程按编号升序兜底可用
    expect(
      broken.read(favoritesProvider).folders.single.sentenceIds,
      <int>[10, 20, 30],
    );

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getBool(AppConstants.keyFavoritesMigrated),
      isNull,
      reason: '失败时若写标志，下次启动就不会再按 level 重排',
    );
    expect(
      prefs.getString(AppConstants.keyFavoriteFolders),
      isNull,
      reason: '失败时若写新键，下次启动会读到错误的顺序',
    );

    // 模拟下次启动：句子数据可用 → 按 level 正确落库
    final retry = _createContainer(repository: _WorkingRepository());
    addTearDown(retry.dispose);
    await _waitForLoad(retry);

    expect(
      retry.read(favoritesProvider).folders.single.sentenceIds,
      <int>[20, 30, 10],
    );
    expect(prefs.getBool(AppConstants.keyFavoritesMigrated), isTrue);
  });

  test('旧键含非数字元素时逐项丢弃，不崩溃', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteIds: '[10,"x",null,20]',
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    expect(
      container.read(favoritesProvider).folders.single.sentenceIds,
      <int>[10, 20],
    );
  });

  test('元素全为非对象时按损坏回退 1 个默认夹', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders: '[1,2,3]',
      AppConstants.keyFavoritesMigrated: true,
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    // 非空数组但一个都没解析出来 = 数据损坏，必须走 PRD §7.2 兜底：
    // 回退为 1 个空默认夹。若这里得到 0 个夹，等于把损坏伪装成
    // 「用户删光了全部夹」，收藏夹将永久不可恢复（QA P2）。
    final state = container.read(favoritesProvider);
    expect(state.folders, hasLength(1));
    expect(state.folders.single.name, '我的收藏');
    expect(state.folders.single.sentenceIds, isEmpty);
    expect(state.isLoaded, isTrue);
  });

  test('新键为空数组时保留空态（不重建默认夹）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders: '[]',
      AppConstants.keyFavoritesMigrated: true,
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    // 与上一个用例的分界线：`[]` 是「用户确实删光了全部夹」的合法空态，
    // 不能自动重建默认夹，否则删掉的夹会自己长回来。
    expect(container.read(favoritesProvider).folders, isEmpty);
    expect(container.read(favoritesProvider).isLoaded, isTrue);
  });
}

ProviderContainer _createContainer({SentenceRepository? repository}) {
  return ProviderContainer(
    overrides: <Override>[
      sentenceListProvider.overrideWith(_FakeSentenceListNotifier.new),
      if (repository != null)
        sentenceRepositoryProvider.overrideWithValue(repository),
    ],
  );
}

Future<void> _waitForLoad(ProviderContainer container) async {
  container.read(favoritesProvider);
  for (var attempt = 0; attempt < 50; attempt++) {
    if (container.read(favoritesProvider).isLoaded) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

class _FakeSentenceListNotifier extends SentenceListNotifier {
  @override
  SentenceListState build() => const SentenceListState(
        sentences: _testSentences,
        sortedSentences: _testSentences,
        isLoading: false,
        sortMode: SortMode.blueBook,
      );
}

class _WorkingRepository extends SentenceRepository {

  @override
  Future<List<Sentence>> loadSentences() async => _testSentences;
}

class _BrokenRepository extends SentenceRepository {
  @override
  Future<List<Sentence>> loadSentences() async =>
      throw StateError('句子数据不可用');
}

const List<Sentence> _testSentences = <Sentence>[
  Sentence(
    blueBookOrder: 10,
    levelOrder: 300,
    level: 4,
    englishText: 'Alpha sentence.',
    chineseText: '句子甲',
  ),
  Sentence(
    blueBookOrder: 20,
    levelOrder: 100,
    level: 2,
    englishText: 'Bravo sentence.',
    chineseText: '句子乙',
  ),
  Sentence(
    blueBookOrder: 30,
    levelOrder: 200,
    level: 3,
    englishText: 'Charlie sentence.',
    chineseText: '句子丙',
  ),
];
