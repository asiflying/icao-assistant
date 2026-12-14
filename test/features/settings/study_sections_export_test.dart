import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/features/settings/widgets/study_sections.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 设置页「导出」分组测试（v3.0.1 修订 2）
///
/// 用户要求：在导出范围单选下方给一个**显式按钮**直接导出收藏夹，
/// 不再只能去收藏夹页的三点菜单里找。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('没有收藏夹时点导出 → 提示「还没有可导出的收藏夹」', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders: '[]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const ExportScopeSection()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();

    expect(find.text('还没有可导出的收藏夹'), findsOneWidget);
  });

  testWidgets('有收藏夹时点导出 → 弹出选择对话框（名称 + 句数）', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"我的收藏","sentenceIds":[10,20,30],"createdAt":0}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const ExportScopeSection()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();

    expect(find.text('选择要导出的收藏夹'), findsOneWidget);
    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('3 句'), findsOneWidget);
    // 导出范围提示复用设置里已选的范围（默认中英对照）
    expect(find.textContaining('导出范围'), findsOneWidget);
  });

  testWidgets('混合情况下空夹也列出（0 句），点击只给提示不导出', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"a","name":"有句子的夹","sentenceIds":[10],"createdAt":0},'
              '{"id":"b","name":"空夹","sentenceIds":[],"createdAt":1}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const ExportScopeSection()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();

    expect(find.text('有句子的夹'), findsOneWidget);
    expect(find.text('空夹'), findsOneWidget);
    expect(find.text('0 句'), findsOneWidget);

    await tester.tap(find.text('空夹'));
    await tester.pumpAndSettle();
    expect(find.text('「空夹」还没有句子'), findsOneWidget);
    // 对话框保持打开，不会进入必然失败的导出流程
    expect(find.text('选择要导出的收藏夹'), findsOneWidget);
  });

  testWidgets('夹内句子全部失效时也算「没有可导出的收藏夹」', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyFavoriteFolders:
          '[{"id":"default","name":"旧收藏","sentenceIds":[999],"createdAt":0}]',
      AppConstants.keyFavoritesMigrated: true,
    });

    await tester.pumpWidget(_wrap(const ExportScopeSection()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();

    expect(find.text('还没有可导出的收藏夹'), findsOneWidget);
    expect(find.text('选择要导出的收藏夹'), findsNothing);
  });
}

/// 句子数据源固定为 10/20/30 三句（测试不读 assets）
Widget _wrap(Widget child) {
  return ProviderScope(
    overrides: [
      sentenceListProvider.overrideWith(_FakeSentenceListNotifier.new),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: child),
      ),
    ),
  );
}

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
