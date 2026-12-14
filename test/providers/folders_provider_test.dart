import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/providers/folders_provider.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 收藏夹数据层测试
///
/// 覆盖验收点 ③④⑤⑥：旧数据迁移（顺序/幂等/脏数据）、新建重名、空名兜底、
/// 多夹归属、拖拽重排持久化、一键重排可撤销。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('无旧数据时创建 1 个空「我的收藏」，并写入迁移标志与新键', () async {
    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final state = container.read(favoritesProvider);
    expect(state.folders, hasLength(1));
    expect(state.folders.first.id, FoldersState.defaultFolderId);
    expect(state.folders.first.name, '我的收藏');
    expect(state.folders.first.sentenceIds, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AppConstants.keyFavoritesMigrated), isTrue);
    expect(prefs.getString(AppConstants.keyFavoriteFolders), isNotNull);
  });

  test('旧键迁移为「我的收藏」，按小蓝本升序，且旧键保留不删', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteIds: '[30,10,20]',
      AppConstants.keyFavoritesSortMode: 'blueBook',
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final folder = container.read(favoritesProvider).folders.single;
    expect(folder.sentenceIds, <int>[10, 20, 30]);

    // 降级回滚依赖：旧键必须原样保留
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppConstants.keyFavoriteIds), '[30,10,20]');
    expect(prefs.getString(AppConstants.keyFavoritesSortMode), 'blueBook');
  });

  test('迁移幂等：第二次启动仍只有 1 个收藏夹', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteIds: '[10,20]',
      AppConstants.keyFavoritesSortMode: 'blueBook',
    });

    final first = _createContainer();
    await _waitForLoad(first);
    expect(first.read(favoritesProvider).folders, hasLength(1));
    first.dispose();

    // 同一个 SharedPreferences 存储（模拟重启后再次读取）
    final second = _createContainer();
    addTearDown(second.dispose);
    await _waitForLoad(second);
    expect(second.read(favoritesProvider).folders, hasLength(1));
    expect(second.read(favoritesProvider).folders.single.sentenceIds, <int>[10, 20]);
  });

  test('旧键 JSON 损坏时创建空默认夹且不崩溃', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteIds: '{坏JSON',
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final state = container.read(favoritesProvider);
    expect(state.folders, hasLength(1));
    expect(state.folders.single.sentenceIds, isEmpty);
  });

  test('新建重名追加序号，空名回落「未命名收藏夹」', () async {
    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final notifier = container.read(favoritesProvider.notifier);
    final first = await notifier.create('生词');
    final second = await notifier.create('生词');
    final third = await notifier.create('   ');

    expect(first.name, '生词');
    expect(second.name, '生词(2)');
    expect(third.name, '未命名收藏夹');
    // id 不能冲突（同一毫秒内连续新建）
    expect(<String>{first.id, second.id, third.id}, hasLength(3));
  });

  test('删除默认收藏夹后不再自动重建（空态是合法状态）', () async {
    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    await container.read(favoritesProvider.notifier).remove(
          FoldersState.defaultFolderId,
        );
    expect(container.read(favoritesProvider).isEmpty, isTrue);
  });

  test('一句可同时属于多个收藏夹，allOrders 为并集', () async {
    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final notifier = container.read(favoritesProvider.notifier);
    final second = await notifier.create('陆空通话');
    await notifier.addSentence(FoldersState.defaultFolderId, 10);
    await notifier.addSentence(second.id, 10);
    await notifier.addSentence(second.id, 20);

    final state = container.read(favoritesProvider);
    expect(state.folderOf(FoldersState.defaultFolderId)!.sentenceIds, <int>[10]);
    expect(state.folderOf(second.id)!.sentenceIds, <int>[10, 20]);
    expect(state.allOrders, <int>{10, 20});
    expect(notifier.isInAnyFolder(10), isTrue);
  });

  test('toggleSentence 勾选/取消勾选即时生效', () async {
    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final notifier = container.read(favoritesProvider.notifier);
    const folderId = FoldersState.defaultFolderId;
    await notifier.toggleSentence(folderId, 10);
    expect(notifier.isInAnyFolder(10), isTrue);
    await notifier.toggleSentence(folderId, 10);
    expect(notifier.isInAnyFolder(10), isFalse);
  });

  test('拖拽重排：newIndex 为「目标位置」语义', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"我的收藏","sentenceIds":[10,20,30],"createdAt":0}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    await container
        .read(favoritesProvider.notifier)
        .reorder(FoldersState.defaultFolderId, 0, 2);

    expect(
      container.read(favoritesProvider).folders.single.sentenceIds,
      <int>[20, 30, 10],
    );
  });

  test('一键按等级重排返回旧顺序，撤销可恢复', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"我的收藏","sentenceIds":[10,20,30],"createdAt":0}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    final container = _createContainer();
    addTearDown(container.dispose);
    await _waitForLoad(container);

    final notifier = container.read(favoritesProvider.notifier);
    const folderId = FoldersState.defaultFolderId;
    // 等级顺序：20(100) → 30(200) → 10(300)
    final oldOrder = await notifier.sortBy(folderId, SortMode.level);
    expect(oldOrder, <int>[10, 20, 30]);
    expect(
      container.read(favoritesProvider).folders.single.sentenceIds,
      <int>[20, 30, 10],
    );

    await notifier.restoreOrder(folderId, oldOrder);
    expect(
      container.read(favoritesProvider).folders.single.sentenceIds,
      <int>[10, 20, 30],
    );
  });
}

/// 构造容器：覆盖句子列表数据源，避免依赖 assets 加载
ProviderContainer _createContainer() {
  return ProviderContainer(
    overrides: [
      sentenceListProvider.overrideWith(_FakeSentenceListNotifier.new),
    ],
  );
}

/// 等待 FoldersNotifier 异步加载完成
Future<void> _waitForLoad(ProviderContainer container) async {
  container.read(favoritesProvider);
  for (var attempt = 0; attempt < 50; attempt++) {
    if (container.read(favoritesProvider).isLoaded) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// 测试句子：小蓝本顺序 10/20/30，等级顺序 20(100)/30(200)/10(300)
class _FakeSentenceListNotifier extends SentenceListNotifier {
  @override
  SentenceListState build() {
    return const SentenceListState(
      sentences: _testSentences,
      sortedSentences: _testSentences,
      isLoading: false,
      sortMode: SortMode.blueBook,
    );
  }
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
