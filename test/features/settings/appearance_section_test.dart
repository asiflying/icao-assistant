import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/theme_settings.dart';
import 'package:icao_assistant/features/settings/widgets/appearance_section.dart';
import 'package:icao_assistant/providers/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 外观分组测试（v3.0.1 修订 3）
///
/// 重点回归真实 Bug：`RadioGroup.onChanged` 只在 groupValue **变化**时回调，
/// 用户当前已是「自定义」时再点「自定义」原本打不开取色面板。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('当前已是「自定义」时再次点击仍弹出取色面板', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyThemeSeedMode: SeedMode.custom.name,
      AppConstants.keyThemeSeedValue: 0xFF7B5EA7,
    });
    final container = _createContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(_wrap(container));
    await tester.pumpAndSettle();

    expect(find.text('自定义主题色'), findsNothing);

    // 「自定义」行被 IgnorePointer 包裹，文字本身不参与命中测试，
    // 点击落在祖先 InkWell 上（这正是要验证的路径），故关掉 warnIfMissed。
    await tester.tap(find.text('自定义'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(
      find.text('自定义主题色'),
      findsOneWidget,
      reason: '已是 custom 时点击必须无条件打开面板',
    );
  });

  testWidgets('预设色下打开面板后取消 → 仍保持「预设色板」，不悄悄变自定义', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppConstants.keyThemeSeedMode: SeedMode.preset.name,
      AppConstants.keyThemeSeedValue: presetSeeds[2].color.toARGB32(),
    });
    final container = _createContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(_wrap(container));
    await tester.pumpAndSettle();
    expect(container.read(themeProvider).seedMode, SeedMode.preset);

    // 「自定义」行被 IgnorePointer 包裹，文字本身不参与命中测试，
    // 点击落在祖先 InkWell 上（这正是要验证的路径），故关掉 warnIfMissed。
    await tester.tap(find.text('自定义'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('自定义主题色'), findsOneWidget);

    // 拖动色相滑块：实时预览会先切到 custom
    await tester.drag(find.byType(Slider).first, const Offset(60, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    final settings = container.read(themeProvider);
    expect(settings.seedMode, SeedMode.preset, reason: '取消要连来源一起还原');
    expect(settings.seedColor?.toARGB32(), presetSeeds[2].color.toARGB32());
  });

  testWidgets('主题色三个选项不再显示解释小字', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final container = _createContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(_wrap(container));
    await tester.pumpAndSettle();

    expect(find.text('跟随系统取色'), findsOneWidget);
    expect(find.text('预设色板'), findsOneWidget);
    expect(find.text('自定义'), findsOneWidget);
    expect(find.text('Android 12+ 使用系统动态取色'), findsNothing);
    expect(find.text('从 6 个预设色中选择'), findsNothing);
    expect(find.text('拖动色相/饱和度取色，支持 HEX 输入'), findsNothing);
  });
}

ProviderContainer _createContainer() {
  final container = ProviderContainer();
  // 触发 build → 异步读盘
  container.read(themeProvider);
  return container;
}

Widget _wrap(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: AppearanceSection()),
      ),
    ),
  );
}
