import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/features/settings/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 设置页整体冒烟测试（v3.0.1 修订 2 / 4 的分组编排）
///
/// 断言两件事：
/// - 「导出」分组有显式导出按钮（不再只能去收藏夹页找）
/// - 「数据备份」两个入口存在，且**都不带副标题**（用户明确要求）
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('设置页包含导出按钮与「数据备份」两个无副标题入口', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SettingsPage())),
    );
    await tester.pumpAndSettle();

    // 滚到底部，确保新分组被构建出来
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pumpAndSettle();

    expect(find.text('导出收藏夹 Word'), findsOneWidget);
    expect(find.text('数据备份'), findsOneWidget);
    expect(find.text('导出用户数据'), findsOneWidget);
    expect(find.text('导入用户数据'), findsOneWidget);

    final backupTiles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .where((tile) {
      final title = tile.title;
      return title is Text &&
          (title.data == '导出用户数据' || title.data == '导入用户数据');
    }).toList();
    expect(backupTiles, hasLength(2));
    expect(
      backupTiles.every((tile) => tile.subtitle == null),
      isTrue,
      reason: '用户要求两个入口都不显示解释小字',
    );
  });
}
