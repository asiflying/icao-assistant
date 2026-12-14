import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/features/settings/widgets/data_backup_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/repo_files.dart';

/// 横切验收（QA 独立验证）
///
/// 1. 「数据备份」两个 ListTile **不得有副标题**（用户硬要求）。
/// 2. 新增/改动的 UI 不得用硬编码颜色（纯黑是**数据**不是颜色常量）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('「数据备份」两个入口都没有 subtitle', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: DataBackupSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tiles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .where((tile) {
      final title = tile.title;
      return title is Text &&
          (title.data == '导出用户数据' || title.data == '导入用户数据');
    }).toList();

    expect(tiles, hasLength(2), reason: '两个入口必须都存在');
    for (final tile in tiles) {
      expect(tile.subtitle, isNull, reason: '用户明确要求去掉解释小字');
    }
  });

  group('硬编码颜色审计', () {
    test('本轮新增的纯 UI 文件（引导页 / 数据备份 / 导出分组）无 Colors.*', () {
      for (final path in <String>[
        'lib/features/onboarding/onboarding_page.dart',
        'lib/features/settings/widgets/data_backup_section.dart',
        'lib/features/settings/widgets/study_sections.dart',
      ]) {
        expect(
          RegExp(r'Colors\.[a-zA-Z]').hasMatch(RepoFiles.read(path)),
          isFalse,
          reason: '$path 应全部取 colorScheme',
        );
      }
    });

    test('例外仅限「叠在用户任意色块上取对比色」：transparent / white / black87', () {
      const allowed = <String>{'transparent', 'white', 'black87'};
      for (final path in <String>[
        'lib/features/settings/widgets/appearance_section.dart',
        'lib/features/settings/widgets/seed_color_picker_sheet.dart',
      ]) {
        final matches =
            RegExp(r'Colors\.([a-zA-Z0-9]+)').allMatches(RepoFiles.read(path));
        for (final match in matches) {
          expect(
            allowed.contains(match.group(1)),
            isTrue,
            reason: '$path 用了 Colors.${match.group(1)}；'
                '预设在任意色相上无法从 colorScheme 取对比色时只允许黑白两选一',
          );
        }
      }
    });

    test('纯黑是预设色「数据」（Color(0xFF000000)），不是 Colors.black 常量', () {
      final source = RepoFiles.read('lib/data/models/theme_settings.dart');
      expect(source.contains('Color(0xFF000000)'), isTrue);
      expect(RegExp(r'Colors\.black').hasMatch(source), isFalse);
    });
  });
}
