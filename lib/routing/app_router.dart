import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/announcements/announcement_history_page.dart';
import '../features/audio_detail/audio_detail_page.dart';
import '../features/audio_list/audio_list_page.dart';
import '../features/feedback/feedback_page.dart';
import '../features/home/home_page.dart';
import '../features/quote/quote_page.dart';
import '../features/settings/about_page.dart';
import '../features/settings/settings_page.dart';
import '../features/terms/user_agreement_page.dart';

/// GoRouter 路由配置
///
/// 使用 StatefulShellRoute.indexedStack 实现三个 Tab 的底部导航（保持各 Tab 状态）。
/// 详情页 /detail/:index 作为独立路由，不在 ShellRoute 内，自动隐藏底部导航栏。
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/audio',
    routes: [
      // 底部导航 Shell（三个 Tab）
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return HomePage(navigationShell: navigationShell);
        },
        branches: [
          // Tab 1: 一言
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/quote',
                builder: (context, state) => const QuotePage(),
              ),
            ],
          ),
          // Tab 2: 听音频
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/audio',
                builder: (context, state) => const AudioListPage(),
              ),
            ],
          ),
          // Tab 3: 设置
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
      // 独立路由：播放详情页（不在 Shell 内，底部导航栏隐藏）
      GoRoute(
        path: '/detail/:index',
        builder: (context, state) {
          final index = int.parse(state.pathParameters['index']!);
          return AudioDetailPage(index: index);
        },
      ),
      // 独立路由：历史公告页（不在 Shell 内，底部导航栏隐藏）
      GoRoute(
        path: '/announcements/history',
        builder: (context, state) => const AnnouncementHistoryPage(),
      ),
      // 独立路由：用户协议页（不在 Shell 内，底部导航栏隐藏）
      GoRoute(
        path: '/user-agreement',
        builder: (context, state) => const UserAgreementPage(),
      ),
      // 独立路由：意见反馈页（不在 Shell 内，底部导航栏隐藏）
      GoRoute(
        path: '/feedback',
        builder: (context, state) => const FeedbackPage(),
      ),
      // 独立路由：关于本应用（不在 Shell 内，底部导航栏隐藏）
      GoRoute(
        path: '/settings/about',
        builder: (context, state) => const AboutPage(),
      ),
    ],
  );
});
