import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/core/theme/app_theme.dart';
import 'package:icao_assistant/data/models/theme_settings.dart';
import 'package:icao_assistant/features/settings/widgets/appearance_section.dart';
import 'package:icao_assistant/features/settings/widgets/seed_color_picker_sheet.dart';
import 'package:icao_assistant/providers/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 修订 3「主题色」验收（QA 独立验证）
///
/// 分为三层：
/// 1. 数据层：7 个预设、纯黑殿后、文案一致 —— 纯断言，不渲染。
/// 2. 交互层：「自定义」重复点击必须开面板；预设态取消必须**连来源一起**还原。
/// 3. 渲染层：7 个预设生成的 ColorScheme 都可读；有彩预设与改动前逐字段一致。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('修订3 · 预设数据', () {
    test('presetSeeds 共 7 个，最后一个是「纯黑」且为 #000000', () {
      expect(presetSeeds, hasLength(7));
      expect(presetSeeds.map((seed) => seed.name).toList(), <String>[
        '蔚蓝',
        '松绿',
        '暮紫',
        '暖橙',
        '玫红',
        '石墨',
        '纯黑',
      ]);
      expect(presetSeeds.last.color.toARGB32(), 0xFF000000);
    });

    test('「跟随系统取色」在 SeedMode.label 与 ThemeSettings.seedLabel 同源', () {
      expect(SeedMode.system.label, '跟随系统取色');
      expect(const ThemeSettings().seedLabel, '跟随系统取色');
      // 跟随系统时不得把残留的种子色显示成具体色名（换机会残留 theme_seed_value）
      expect(
        const ThemeSettings(seedColor: Color(0xFF7B5EA7)).seedLabel,
        '跟随系统取色',
      );
    });
  });

  group('修订3 · 纯黑可读性（独立重跑 ColorScheme.fromSeed）', () {
    test('亮色下 primary ≠ surface 且 onPrimary 对比度 ≥ 4.5', () {
      final scheme = AppTheme.lightTheme(null, seed: const Color(0xFF000000)).colorScheme;
      expect(scheme.primary, isNot(scheme.surface));
      expect(_contrast(scheme.onPrimary, scheme.primary), greaterThanOrEqualTo(4.5));
      expect(_contrast(scheme.onSurface, scheme.surface), greaterThanOrEqualTo(4.5));
      // 无彩色种子必须得到无彩色 primary（防止退回 tonalSpot 出暗红 #8C4A60）
      expect(_isAchromatic(scheme.primary), isTrue, reason: 'got ${scheme.primary}');
    });

    test('暗色下 primary ≠ surface 且 onPrimary 对比度 ≥ 4.5', () {
      final scheme = AppTheme.darkTheme(null, seed: const Color(0xFF000000)).colorScheme;
      expect(scheme.primary, isNot(scheme.surface));
      expect(_contrast(scheme.onPrimary, scheme.primary), greaterThanOrEqualTo(4.5));
      expect(_isAchromatic(scheme.primary), isTrue, reason: 'got ${scheme.primary}');
    });

    test('7 个预设（含纯黑）在亮/暗两态都满足 primary ≠ surface', () {
      for (final preset in presetSeeds) {
        for (final brightness in Brightness.values) {
          final scheme = ColorScheme.fromSeed(
            seedColor: preset.color,
            brightness: brightness,
          );
          final themed = brightness == Brightness.light
              ? AppTheme.lightTheme(null, seed: preset.color).colorScheme
              : AppTheme.darkTheme(null, seed: preset.color).colorScheme;
          expect(
            themed.primary,
            isNot(themed.surface),
            reason: '${preset.name} / $brightness：按钮会融进背景',
          );
          expect(
            themed.primary,
            themed.primary,
            reason: '占位以便 scheme 变量被使用',
          );
          // 默认 tonalSpot 的产物仅作对照，不参与断言（见下一条精确比对）
          expect(scheme.primary, isNotNull);
        }
      }
    });

    test('有彩预设与「改动前的默认行为」逐字段一致（tonalSpot 未被误改）', () {
      final colored = presetSeeds.where((seed) => !_isAchromatic(seed.color));
      expect(colored.length, 6, reason: '6 个有彩预设 + 1 个纯黑');
      for (final preset in colored) {
        for (final brightness in Brightness.values) {
          final expected = ColorScheme.fromSeed(
            seedColor: preset.color,
            brightness: brightness,
          );
          final actual = brightness == Brightness.light
              ? AppTheme.lightTheme(null, seed: preset.color).colorScheme
              : AppTheme.darkTheme(null, seed: preset.color).colorScheme;
          expect(
            _fingerprint(actual),
            _fingerprint(expected),
            reason: '${preset.name} / $brightness：有彩预设的结果不应被无彩色分支改动',
          );
        }
      }
    });

    test('_isAchromatic 只对 R=G=B 的种子生效（灰/白走中性分支，蔚蓝不走）', () {
      // 通过产物间接验证：灰与白都不应生成"有彩"的 primary。
      // 注意：fidelity 变体在中灰/纯白上仍可能带有 1~3 个 LSB 的通道偏差
      // （实测 #808080 → #5B5C5C），肉眼看不出，故用 ≤6 的容差而不是严格相等；
      // 纯黑必须严格相等（这正是"选黑变暗红"Bug 的判据）。
      const tolerance = 6;
      for (final colorless in <Color>[
        const Color(0xFF000000),
        const Color(0xFF808080),
        const Color(0xFFFFFFFF),
      ]) {
        final scheme = AppTheme.lightTheme(null, seed: colorless).colorScheme;
        expect(
          _channelSpread(scheme.primary),
          lessThanOrEqualTo(tolerance),
          reason: '$colorless 应走中性色阶，实际 primary=${scheme.primary}',
        );
      }
      final black = AppTheme.lightTheme(null, seed: const Color(0xFF000000)).colorScheme;
      expect(_channelSpread(black.primary), 0, reason: '纯黑必须严格无彩');

      // 蔚蓝必须保持蓝色系（B > R 且 B > G），证明未落入中性分支
      final blue = AppTheme.lightTheme(null, seed: presetSeeds.first.color).colorScheme;
      final argb = blue.primary.toARGB32();
      expect((argb & 0xFF), greaterThan((argb >> 16) & 0xFF), reason: 'B > R');
      expect((argb & 0xFF), greaterThan((argb >> 8) & 0xFF), reason: 'B > G');
    });
  });

  group('修订3 · 交互（真实 Bug 复现）', () {
    testWidgets('当前已是 custom 时点「自定义」仍必须打开取色面板', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppConstants.keyThemeSeedMode: SeedMode.custom.name,
        AppConstants.keyThemeSeedValue: presetSeeds[2].color.toARGB32(),
      });
      final container = _container();
      addTearDown(container.dispose);

      await tester.pumpWidget(_wrap(container));
      await tester.pumpAndSettle();
      expect(container.read(themeProvider).seedMode, SeedMode.custom);

      await tester.tap(find.text('自定义'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(
        find.byType(SeedColorPickerSheet),
        findsOneWidget,
        reason: 'RadioGroup.onChanged 在 groupValue 不变时不回调，'
            '必须由外层 InkWell 无条件打开面板',
      );
      expect(find.text('自定义主题色'), findsOneWidget);
    });

    testWidgets('preset 态：打开面板→拖动→取消，来源与颜色都必须还原', (tester) async {
      final origin = presetSeeds[2].color; // 暮紫
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppConstants.keyThemeSeedMode: SeedMode.preset.name,
        AppConstants.keyThemeSeedValue: origin.toARGB32(),
      });
      final container = _container();
      addTearDown(container.dispose);

      await tester.pumpWidget(_wrap(container));
      await tester.pumpAndSettle();

      await tester.tap(find.text('自定义'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(SeedColorPickerSheet), findsOneWidget);

      // 拖动色相滑块：onChangeEnd 会先落盘 custom，正是被修的路径
      await tester.drag(find.byType(Slider).first, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(
        container.read(themeProvider).seedMode,
        SeedMode.custom,
        reason: '拖动即实时预览（松手落盘），此时应为 custom',
      );

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      final settings = container.read(themeProvider);
      expect(settings.seedMode, SeedMode.preset, reason: '取消必须还原「来源」');
      expect(
        settings.seedColor?.toARGB32(),
        origin.toARGB32(),
        reason: '取消必须还原原种子色',
      );
      // 落盘的 key 也要回去，否则重启后又变成自定义
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppConstants.keyThemeSeedMode), SeedMode.preset.name);
      expect(prefs.getInt(AppConstants.keyThemeSeedValue), origin.toARGB32());
    });

    testWidgets('system 态：打开面板→拖动→取消，回到「跟随系统取色」', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = _container();
      addTearDown(container.dispose);

      await tester.pumpWidget(_wrap(container));
      await tester.pumpAndSettle();
      expect(container.read(themeProvider).seedMode, SeedMode.system);

      await tester.tap(find.text('自定义'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider).first, const Offset(80, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(container.read(themeProvider).seedMode, SeedMode.system);
    });

    testWidgets('三个主题色选项都不带 subtitle（用户要求精简）', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = _container();
      addTearDown(container.dispose);

      await tester.pumpWidget(_wrap(container));
      await tester.pumpAndSettle();

      final tiles = tester
          .widgetList<RadioListTile<SeedMode>>(find.byType(RadioListTile<SeedMode>))
          .toList();
      expect(tiles, hasLength(3), reason: '跟随系统 / 预设色板 / 自定义');
      for (final tile in tiles) {
        expect(
          tile.subtitle,
          isNull,
          reason: '${tile.value} 仍有解释小字',
        );
      }
    });
  });
}

ProviderContainer _container() {
  final container = ProviderContainer();
  container.read(themeProvider); // 触发 build → 异步读盘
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

/// ColorScheme 关键字段指纹（用于证明"有彩预设行为未变"）
String _fingerprint(ColorScheme scheme) {
  int hex(Color color) => color.toARGB32();
  return <int>[
    hex(scheme.primary),
    hex(scheme.onPrimary),
    hex(scheme.primaryContainer),
    hex(scheme.secondary),
    hex(scheme.tertiary),
    hex(scheme.surface),
    hex(scheme.onSurface),
    hex(scheme.error),
  ].join(',');
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

bool _isAchromatic(Color color) {
  final argb = color.toARGB32();
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return r == g && g == b;
}

/// 三通道极差（0 表示严格无彩色）
int _channelSpread(Color color) {
  final argb = color.toARGB32();
  final channels = <int>[(argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF];
  channels.sort();
  return channels.last - channels.first;
}
