import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/features/favorites/favorites_page.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 收藏夹列表页组件测试
///
/// v3 起 `/favorites` 是「收藏夹列表」而非句子列表：
/// - 无收藏夹时显示空态 + 新建入口
/// - 有收藏夹时显示名称与有效句数（与详情页同源的 `folderSentencesProvider`）
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('没有任何收藏夹时显示空态与新建入口', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders: '[]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const FavoritesPage()));
    await tester.pumpAndSettle();

    expect(find.text('还没有收藏夹'), findsOneWidget);
    expect(find.text('新建收藏夹'), findsOneWidget);
  });

  testWidgets('有收藏夹时显示名称与句数', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"我的收藏","sentenceIds":[10,20,30],"createdAt":0}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const FavoritesPage()));
    await tester.pumpAndSettle();

    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('3 句'), findsOneWidget);
  });

  testWidgets('夹内句子全部下架时显示「还没有句子」', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"旧收藏","sentenceIds":[999],"createdAt":0}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const FavoritesPage()));
    await tester.pumpAndSettle();

    expect(find.text('旧收藏'), findsOneWidget);
    expect(find.text('还没有句子'), findsOneWidget);
  });
}

/// 用 ProviderScope 包裹被测页面，并覆盖句子数据源
Widget _wrap(Widget child) {
  return ProviderScope(
    overrides: [
      sentenceListProvider.overrideWith(_FakeSentenceListNotifier.new),
    ],
    child: MaterialApp(home: child),
  );
}

/// 测试句子：小蓝本顺序 10/20/30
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
