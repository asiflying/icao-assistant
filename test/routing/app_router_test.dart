import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:icao_assistant/routing/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 路由表契约测试（R-01 / R-14）
///
/// 最高危回归点：`/favorites` 是「听音频」页右上角星标入口的跳转目标。
/// 若只注册 `/favorites/:folderId` 而漏掉无参路径，点击入口会 404 / 白屏。
/// 这里同时锁定「路由表存在性」与「真实可渲染」两层。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('路由表包含全部 v3.0.1 路径，且 /favorites 先于 /favorites/:folderId', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);

    final paths = _collectPaths(router.configuration.routes);
    expect(
      paths,
      containsAll(<String>[
        '/quote',
        '/audio',
        '/settings',
        '/detail/:index',
        '/favorites',
        '/favorites/:folderId',
        '/stats',
        '/report',
      ]),
    );

    final topLevel = router.configuration.routes
        .whereType<GoRoute>()
        .map((route) => route.path)
        .toList();
    expect(
      topLevel.indexOf('/favorites'),
      lessThan(topLevel.indexOf('/favorites/:folderId')),
      reason: 'go_router 按声明顺序匹配：/favorites 必须排在参数路由之前，'
          '否则无参入口会被 /favorites/:folderId 吞掉',
    );
  });

  testWidgets('点击入口跳转的 /favorites 可真实渲染收藏夹页（非 404/白屏）', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);

    // 模拟「听音频」页 `context.push('/favorites')`
    router.go('/favorites');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    // 单次 pump 即可确认路由已解析并构建页面（避免 CircularProgressIndicator
    // 的无限动画导致 pumpAndSettle 超时）
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('收藏夹'), findsWidgets, reason: 'AppBar 标题应渲染');
    expect(find.byIcon(Icons.create_new_folder_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('initialLocation 指向新首页 /quote（Tab1 升级为备考首页）', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);

    expect(router.routeInformationProvider.value.uri.path, '/quote');
  });
}

Set<String> _collectPaths(List<RouteBase> routes) {
  final paths = <String>{};
  void walk(List<RouteBase> list) {
    for (final route in list) {
      if (route is GoRoute) {
        paths.add(route.path);
        walk(route.routes);
      } else if (route is StatefulShellRoute) {
        for (final branch in route.branches) {
          walk(branch.routes);
        }
      }
    }
  }

  walk(routes);
  return paths;
}
