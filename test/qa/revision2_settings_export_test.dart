import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/features/settings/widgets/study_sections.dart';
import 'package:icao_assistant/providers/sentence_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/repo_files.dart';

/// 修订 2「设置内直接导出收藏夹」验收（QA 独立验证）
///
/// 入口链路必须完整：设置页按钮 → 收藏夹选择对话框 → 结果弹窗。
/// 三个边界（无夹 / 全空夹 / 点空夹）都不能走进"必然失败"的导出流程。
///
/// 注意：「写 docx + 成功弹窗」这一段是真实文件 IO，widget test 的 FakeAsync
/// 不会推进它（不是产品缺陷），因此由 `revision2_export_service_e2e_test.dart`
/// 用普通 test + mock path_provider 独立验证。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('导出按钮存在于「导出」分组，文案与范围单选同屏', (tester) async {
    await _pump(tester, foldersJson: '[]');

    expect(find.text('导出'), findsWidgets);
    expect(find.text('导出收藏夹 Word'), findsOneWidget);
    expect(find.byType(FilledButton), findsWidgets);
    // 范围单选在按钮上方（选范围 → 点导出的完整链路）
    expect(find.text('中英对照'), findsOneWidget);
  });

  testWidgets('0 个收藏夹 → 只提示，不进入选择对话框', (tester) async {
    await _pump(tester, foldersJson: '[]');

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();

    expect(find.text('还没有可导出的收藏夹'), findsOneWidget);
    expect(find.text('选择要导出的收藏夹'), findsNothing);
  });

  testWidgets('全部收藏夹都没有有效句子 → 只提示，不进入选择对话框', (tester) async {
    // 10 / 20 已下架（测试句子池只有 100/200/300），因此两个夹的有效句数都是 0
    await _pump(
      tester,
      foldersJson: '[{"id":"a","name":"甲夹","sentenceIds":[10],"createdAt":0},'
          '{"id":"b","name":"乙夹","sentenceIds":[20,21],"createdAt":1}]',
    );

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();

    expect(find.text('还没有可导出的收藏夹'), findsOneWidget);
    expect(find.text('选择要导出的收藏夹'), findsNothing);
  });

  testWidgets('点空夹 → 明确提示该夹名且对话框不关闭', (tester) async {
    await _pump(
      tester,
      foldersJson: '[{"id":"a","name":"有句子","sentenceIds":[100],"createdAt":0},'
          '{"id":"b","name":"空夹子","sentenceIds":[],"createdAt":1}]',
    );

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();
    expect(find.text('选择要导出的收藏夹'), findsOneWidget);
    expect(find.text('1 句'), findsOneWidget);
    expect(find.text('0 句'), findsOneWidget);

    await tester.tap(find.text('空夹子'));
    await tester.pumpAndSettle();

    expect(find.text('「空夹子」还没有句子'), findsOneWidget);
    expect(find.text('选择要导出的收藏夹'), findsOneWidget, reason: '不能悄悄关掉对话框');
  });

  testWidgets('选中有效收藏夹 → 对话框关闭并接手导出流程', (tester) async {
    await _pump(
      tester,
      foldersJson: '[{"id":"a","name":"我的收藏","sentenceIds":[100,200],"createdAt":0}]',
    );

    await tester.tap(find.text('导出收藏夹 Word'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的收藏'));
    await tester.pumpAndSettle();

    // 后续的「写 docx → 结果弹窗」是真实文件 IO，在 widget test 的 FakeAsync
    // 里不会完成（不是产品缺陷，见 revision2_export_service_e2e_test.dart 的说明）。
    // 这里能验证的是：选择被接受、选择对话框关闭、没有误报「空夹」提示。
    expect(find.text('选择要导出的收藏夹'), findsNothing, reason: '选中后应关闭选择器');
    expect(find.text('「我的收藏」还没有句子'), findsNothing);
    expect(find.text('还没有可导出的收藏夹'), findsNothing);
  });

  test('设置页导出按钮最终接到共用的 FolderExporter（结果弹窗与收藏夹页同一实现）', () {
    final source =
        RepoFiles.read('lib/features/settings/widgets/study_sections.dart');
    expect(source.contains('FolderExporter.export(context, ref, picked)'), isTrue);
    expect(
      source.contains('favorites/widgets/export_result_dialog.dart'),
      isTrue,
      reason: '结果弹窗必须复用，不能复制出第二套文案',
    );
  });
}

Future<void> _pump(
  WidgetTester tester, {
  required String foldersJson,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    AppConstants.keyFavoriteFolders: foldersJson,
    AppConstants.keyFavoritesMigrated: true,
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sentenceListProvider.overrideWith(_FakeSentenceListNotifier.new),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: ExportScopeSection())),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeSentenceListNotifier extends SentenceListNotifier {
  @override
  SentenceListState build() => const SentenceListState(
        sentences: _sentences,
        sortedSentences: _sentences,
        isLoading: false,
        sortMode: SortMode.blueBook,
      );
}

const List<Sentence> _sentences = <Sentence>[
  Sentence(
    blueBookOrder: 100,
    levelOrder: 100,
    level: 2,
    englishText: 'Alpha.',
    chineseText: '甲',
  ),
  Sentence(
    blueBookOrder: 200,
    levelOrder: 200,
    level: 3,
    englishText: 'Bravo.',
    chineseText: '乙',
  ),
  Sentence(
    blueBookOrder: 300,
    levelOrder: 300,
    level: 4,
    englishText: 'Charlie.',
    chineseText: '丙',
  ),
];
