import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/features/onboarding/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 首次使用指引测试（v3.0.1 修订 5）
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('共 4 页，可逐页前进', (tester) async {
    await tester.pumpWidget(_wrap(OnboardingPage(onDone: () {})));
    await tester.pumpAndSettle();

    expect(find.text('听音频练听写'), findsOneWidget);
    expect(find.text('跳过'), findsOneWidget);
    expect(find.text('下一步'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('收藏夹整理句子'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('首页与学习统计'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('数据备份与迁移'), findsOneWidget);
    // 最后一页按钮文案切换为「开始使用」
    expect(find.text('开始使用'), findsOneWidget);
    expect(find.text('下一步'), findsNothing);
  });

  testWidgets('点「跳过」写入 onboarding_done 并回调，之后不再需要展示', (tester) async {
    var done = false;
    await tester.pumpWidget(_wrap(OnboardingPage(onDone: () => done = true)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();

    expect(done, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AppConstants.keyOnboardingDone), isTrue);
    // 下一次启动不再展示（app.dart 用的就是这条判定）
    expect(shouldShowOnboarding(prefs), isFalse);
  });

  testWidgets('看完最后一页点「开始使用」同样落盘', (tester) async {
    var done = false;
    await tester.pumpWidget(_wrap(OnboardingPage(onDone: () => done = true)));
    await tester.pumpAndSettle();

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('下一步'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('开始使用'));
    await tester.pumpAndSettle();

    expect(done, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(shouldShowOnboarding(prefs), isFalse);
  });

  test('未完成引导时 shouldShowOnboarding 为 true（老用户升级也会看一次）', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(shouldShowOnboarding(prefs), isTrue);
  });
}

Widget _wrap(Widget child) => MaterialApp(home: child);
