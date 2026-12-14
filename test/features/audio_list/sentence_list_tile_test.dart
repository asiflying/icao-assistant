import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/features/audio_list/widgets/sentence_list_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SentenceListTile 组件测试
///
/// 覆盖：
/// - 收藏标记 / 播放中图标随入参变化
/// - 从收藏夹进入播放页必须携带 `source=folder&folder=<id>`
///   （只带 source 时详情页会回落默认夹，索引会指向另一句）
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('SentenceListTile - 收藏标记', () {
    testWidgets('isFavorite 为 true 时应显示金色五角星', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SentenceListTile(
            sentence: _sentence,
            index: 0,
            isFavorite: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.star), findsOneWidget);
    });

    testWidgets('isFavorite 为 false 时不应显示五角星', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SentenceListTile(
            sentence: _sentence,
            index: 0,
            isFavorite: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.star), findsNothing);
    });

    testWidgets('isPlaying 为 true 时应显示播放中图标', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SentenceListTile(
            sentence: _sentence,
            index: 0,
            isPlaying: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.volume_up), findsOneWidget);
    });

    testWidgets('未听过的句子应显示「未听过」', (tester) async {
      await tester.pumpWidget(
        _wrap(const SentenceListTile(sentence: _sentence, index: 0)),
      );
      await tester.pumpAndSettle();

      expect(find.text('未听过'), findsOneWidget);
    });
  });

  group('SentenceListTile - 跳转路由', () {
    testWidgets('收藏夹来源应跳转到 /detail/:index?source=folder&folder=id', (
      tester,
    ) async {
      final locations = <Uri>[];
      final router = _buildRouter(
        onDetail: locations.add,
        child: const SentenceListTile(
          sentence: _sentence,
          index: 3,
          isFavorite: true,
          source: PlaylistSource.folder,
          folderId: 'f123',
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(locations, hasLength(1));
      expect(locations.single.path, '/detail/3');
      expect(locations.single.queryParameters['source'], 'folder');
      expect(locations.single.queryParameters['folder'], 'f123');
    });

    testWidgets('收藏夹来源缺 folderId 时应回落默认夹', (tester) async {
      final locations = <Uri>[];
      final router = _buildRouter(
        onDetail: locations.add,
        child: const SentenceListTile(
          sentence: _sentence,
          index: 1,
          source: PlaylistSource.folder,
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(locations.single.queryParameters['folder'], 'default');
    });

    testWidgets('全量列表来源应跳转到 /detail/:index 且不带 source', (tester) async {
      final locations = <Uri>[];
      final router = _buildRouter(
        onDetail: locations.add,
        child: const SentenceListTile(
          sentence: _sentence,
          index: 7,
          source: PlaylistSource.all,
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(locations, hasLength(1));
      expect(locations.single.path, '/detail/7');
      expect(locations.single.queryParameters['source'], isNull);
    });
  });
}

const Sentence _sentence = Sentence(
  blueBookOrder: 10,
  levelOrder: 300,
  level: 4,
  englishText: 'Alpha sentence.',
  chineseText: '句子甲',
);

/// 用 ProviderScope 包裹（SentenceListTile 需要读取收听次数）
Widget _wrap(Widget child) {
  return ProviderScope(child: MaterialApp(home: Scaffold(body: child)));
}

/// 构造测试用 GoRouter：首页渲染 [child]，详情页仅记录访问 URI
GoRouter _buildRouter({
  required Widget child,
  required void Function(Uri) onDetail,
}) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => Scaffold(body: child)),
      GoRoute(
        path: '/detail/:index',
        builder: (context, state) {
          onDetail(state.uri);
          return const SizedBox.shrink();
        },
      ),
    ],
  );
}
