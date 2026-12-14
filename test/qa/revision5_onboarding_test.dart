import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/features/onboarding/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/repo_files.dart';

/// 修订 5「首次使用引导」验收（QA 独立验证）
///
/// 关键判定只有一条：`onboarding_done != true` 就展示一次。
/// 老用户（已接受条款、没有这个新 key）必须看得到，否则新功能无人发现。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('引导闸门 shouldShowOnboarding', () {
    test('全新安装（无任何 key）→ 需要展示', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      expect(shouldShowOnboarding(prefs), isTrue);
    });

    test('老用户（已接受条款但无 onboarding_done）→ 也要展示一次', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppConstants.keyTermsAccepted: true,
        AppConstants.keyThemeMode: 'dark',
        AppConstants.keyFavoriteFolders: '[]',
      });
      final prefs = await SharedPreferences.getInstance();
      expect(shouldShowOnboarding(prefs), isTrue);
    });

    test('已完成引导 → 不再展示', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppConstants.keyTermsAccepted: true,
        AppConstants.keyOnboardingDone: true,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(shouldShowOnboarding(prefs), isFalse);
    });
  });

  group('引导页本体', () {
    testWidgets('共 4 页，且有「跳过」入口', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.pumpWidget(
        const MaterialApp(home: OnboardingPage(onDone: _noop)),
      );
      await tester.pumpAndSettle();

      expect(find.text('跳过'), findsOneWidget);
      // PageView 的页数就是内容页数（4）
      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.childrenDelegate.estimatedChildCount, 4);
      // 第一页可见
      expect(find.text('听音频练听写'), findsOneWidget);
    });

    testWidgets('跳过 → 写 onboarding_done 且回调宿主关闭覆盖层', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(home: OnboardingPage(onDone: () => closed = true)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('跳过'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppConstants.keyOnboardingDone), isTrue);
      expect(shouldShowOnboarding(prefs), isFalse, reason: '下次启动不再出现');
    });

    testWidgets('走完 4 页后按钮变「开始使用」并同样落盘', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(home: OnboardingPage(onDone: () => closed = true)),
      );
      await tester.pumpAndSettle();

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('下一步'));
        await tester.pumpAndSettle();
      }
      expect(find.text('开始使用'), findsOneWidget);
      await tester.tap(find.text('开始使用'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppConstants.keyOnboardingDone), isTrue);
    });

    test('引导页不使用硬编码颜色（全走 colorScheme，跟随主题色/纯黑）', () {
      final source = RepoFiles.read('lib/features/onboarding/onboarding_page.dart');
      expect(
        RegExp(r'Colors\.[a-zA-Z]').hasMatch(source),
        isFalse,
        reason: '引导页必须跟随主题，不能出现 Colors.*',
      );
    });

    test('app.dart 的覆盖顺序：条款优先 → 引导页 → 主界面', () {
      final source = RepoFiles.read('lib/app.dart');
      final termsIndex = source.indexOf('if (!_termsAccepted)');
      final onboardingIndex = source.indexOf('if (!_onboardingDone)');
      final fallthroughIndex = source.indexOf('return child!;');
      expect(termsIndex, greaterThan(0));
      expect(onboardingIndex, greaterThan(termsIndex), reason: '条款必须先同意');
      expect(fallthroughIndex, greaterThan(onboardingIndex), reason: '引导完才放行主界面');
      expect(source.contains('OnboardingPage(onDone: _finishOnboarding)'), isTrue,
          reason: '引导完成后必须由宿主关闭覆盖层（不依赖重启）');
    });
  });
}

void _noop() {}
