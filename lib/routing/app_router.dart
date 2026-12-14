import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/sentence_model.dart';
import '../features/announcements/announcement_history_page.dart';
import '../features/audio_detail/audio_detail_page.dart';
import '../features/audio_list/audio_list_page.dart';
import '../features/favorites/favorites_page.dart';
import '../features/favorites/folder_detail_page.dart';
import '../features/feedback/feedback_page.dart';
import '../features/home/home_dashboard_page.dart';
import '../features/home/home_page.dart';
import '../features/report/report_page.dart';
import '../features/settings/about_page.dart';
import '../features/settings/settings_page.dart';
import '../features/stats/stats_page.dart';
import '../features/terms/user_agreement_page.dart';
import '../providers/folders_provider.dart';

/// 供启动检查等场景在 App 根 context 之外弹出对话框使用
final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// GoRouter 路由配置
///
/// 使用 StatefulShellRoute.indexedStack 实现三个 Tab 的底部导航（保持各 Tab 状态）。
/// 详情页 /detail/:index 作为独立路由，不在 ShellRoute 内，自动隐藏底部导航栏。
///
/// v3.0.1 变更：
/// - `/quote` 路径**保持不变**（保住深链与 initialLocation），指向备考首页
/// - 新增 `/stats`（统计详情）、`/report`（阶段报告）、`/favorites/:folderId`（收藏夹详情）
/// - `/detail/:index` 支持 `source=folder&folder=<id>`（旧 `source=favorites` 仍兼容）
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    // 首屏即首页：G1 要求打开 App 第一眼看到倒计时与今日指标
    initialLocation: '/quote',
    routes: [
      // 底部导航 Shell（三个 Tab）
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return HomePage(navigationShell: navigationShell);
        },
        branches: [
          // Tab 1: 首页（原「一言」页升级，路径保持 /quote）
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/quote',
                builder: (context, state) => const HomeDashboardPage(),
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
      //
      // 查询参数 source 指定播放列表来源：
      // - 缺省 / 其他值 → PlaylistSource.all（「听音频」全量列表）
      // - "folder"（或旧值 "favorites"）→ PlaylistSource.folder
      // 查询参数 folder 指定收藏夹 ID，缺省回落默认夹。
      // index 始终表示句子在该来源列表中的位置。
      GoRoute(
        path: '/detail/:index',
        builder: (context, state) {
          final index = int.tryParse(state.pathParameters['index'] ?? '') ?? 0;
          final source =
              PlaylistSource.fromString(state.uri.queryParameters['source']);
          // 只带 source=folder 而缺 folder 时兜底默认夹，避免索引指向错误列表
          final folderId = source == PlaylistSource.folder
              ? (state.uri.queryParameters['folder'] ??
                  FoldersState.defaultFolderId)
              : null;
          return AudioDetailPage(
            index: index,
            source: source,
            folderId: folderId,
          );
        },
      ),
      // 独立路由：收藏夹列表（不在 Shell 内，底部导航栏隐藏）
      GoRoute(
        path: '/favorites',
        builder: (context, state) => const FavoritesPage(),
      ),
      // 独立路由：收藏夹详情
      GoRoute(
        path: '/favorites/:folderId',
        builder: (context, state) {
          final folderId =
              state.pathParameters['folderId'] ?? FoldersState.defaultFolderId;
          return FolderDetailPage(folderId: folderId);
        },
      ),
      // 独立路由：学习统计详情
      GoRoute(
        path: '/stats',
        builder: (context, state) => const StatsPage(),
      ),
      // 独立路由：阶段备考学习报告
      GoRoute(
        path: '/report',
        builder: (context, state) => const ReportPage(),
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

/// 供启动检查等场景在 App 根 context 之外弹出对话框使用
GlobalKey<NavigatorState> get rootNavigatorKey => _rootNavigatorKey;
