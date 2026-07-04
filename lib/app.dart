import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import './core/constants/app_constants.dart';
import './core/theme/app_theme.dart';
import './features/terms/terms_page.dart';
import './providers/theme_provider.dart';
import './routing/app_router.dart';
import './services/update_service.dart';

/// 应用根 Widget
///
/// 使用 DynamicColorBuilder 包裹 MaterialApp，实现 Android 12+ 动态取色。
/// 低版本设备回退到固定蓝色种子色。
/// 首次启动时检查是否已接受使用条款，未接受则显示条款页面覆盖主界面。
/// 条款接受后，启动自动检查更新和公告（5 秒延迟，每天仅一次）。
class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  /// 是否已接受使用条款
  bool _termsAccepted = false;

  /// 是否已完成条款检查（避免首帧闪烁）
  bool _initialized = false;

  /// 是否已触发启动检查（避免重复触发）
  bool _startupCheckTriggered = false;

  @override
  void initState() {
    super.initState();
    // 异步读取条款接受状态，不阻塞 UI
    _checkTermsAccepted();
  }

  /// 异步检查用户是否已接受使用条款
  Future<void> _checkTermsAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    final accepted = prefs.getBool(AppConstants.keyTermsAccepted) ?? false;
    if (mounted) {
      setState(() {
        _termsAccepted = accepted;
        _initialized = true;
      });

      // 条款已接受时，触发启动自动检查（仅一次）
      if (accepted && !_startupCheckTriggered) {
        _startupCheckTriggered = true;
        // 延迟触发，确保 UI 已完全构建
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            UpdateService.performStartupCheck(context, ref);
          }
        });
      }
    }
  }

  /// 标记用户已接受条款并持久化
  Future<void> _acceptTerms() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.keyTermsAccepted, true);
    if (mounted) {
      setState(() => _termsAccepted = true);

      // 首次接受条款后，触发启动自动检查
      if (!_startupCheckTriggered) {
        _startupCheckTriggered = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            UpdateService.performStartupCheck(context, ref);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeModePref = ref.watch(themeProvider);
    final router = ref.watch(appRouterProvider);

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return MaterialApp.router(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          // 主题配置
          theme: AppTheme.lightTheme(lightDynamic),
          darkTheme: AppTheme.darkTheme(darkDynamic),
          themeMode: themeModePref.toThemeMode(),
          // 路由配置
          routerConfig: router,
          // 条款检查：未接受条款时显示条款页面覆盖主界面
          builder: (context, child) {
            // 初始化未完成时显示空白（避免闪烁）
            if (!_initialized) {
              return const ColoredBox(
                color: Colors.white,
                child: SizedBox.expand(),
              );
            }
            // 未接受条款时显示条款页面
            if (!_termsAccepted) {
              return TermsPage(
                onAccepted: _acceptTerms,
              );
            }
            return child!;
          },
        );
      },
    );
  }
}
