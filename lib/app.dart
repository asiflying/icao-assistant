import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import './core/constants/app_constants.dart';
import './core/theme/app_theme.dart';
import './data/models/theme_settings.dart';
import './features/onboarding/onboarding_page.dart';
import './features/terms/terms_page.dart';
import './providers/clock_provider.dart';
import './providers/stats_provider.dart';
import './providers/study_settings_provider.dart';
import './providers/theme_provider.dart';
import './routing/app_router.dart';
import './services/exam_service.dart';
import './services/update_service.dart';

/// 应用根 Widget
///
/// 使用 DynamicColorBuilder 包裹 MaterialApp，实现 Android 12+ 动态取色；
/// 当用户选择了预设色/自定义色时**不向主题传动态色**（种子色优先）。
/// 首次启动时检查是否已接受使用条款，未接受则显示条款页面覆盖主界面。
/// 条款接受后，启动自动检查更新和公告（5 秒延迟，每天仅一次）。
///
/// 同时承担「进入软件次数」埋点（D8）：
/// - `initState` → 冷启动计入一次
/// - `didChangeAppLifecycleState(resumed)` → 回到前台计入一次
/// - 30 秒内重复切换由 `StatsStore` 去重；条款未接受也计入（A5）
/// - 进入后台/失活时强制落盘统计（崩溃最多丢 5 秒）
class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  /// 是否已接受使用条款
  bool _termsAccepted = false;

  /// 是否已完成条款检查（避免首帧闪烁）
  bool _initialized = false;

  /// 是否已完成首次使用功能指引（`onboarding_done` 为 true 时不再展示）
  bool _onboardingDone = true;

  /// 是否已触发启动检查（避免重复触发）
  bool _startupCheckTriggered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 冷启动计入一次进入次数（30s 去重由存储层负责）
    _recordLaunch();
    // 异步读取条款接受状态，不阻塞 UI
    _checkTermsAccepted();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // 回前台：计次 + 校准日期（跨零点后首页倒计时/日历立即正确）
        _recordLaunch();
        ref.read(clockProvider.notifier).refresh();
        _scheduleExamTasks();
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // 立刻把内存中的统计落盘（最多丢 5 秒 -> 这里直接 0 丢）
        ref.read(statsCollectorProvider).onLifecyclePaused();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  void _recordLaunch() {
    // 统计读盘是异步的，recordLaunch 内部会等待加载完成再计次
    ref.read(statsProvider.notifier).recordLaunch();
  }

  /// 异步检查用户是否已接受使用条款
  Future<void> _checkTermsAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    final accepted = prefs.getBool(AppConstants.keyTermsAccepted) ?? false;
    // 与条款同一批读取：两者一起 setState，避免先闪一帧主界面再盖上引导页
    final onboardingDone = !shouldShowOnboarding(prefs);
    if (mounted) {
      setState(() {
        _termsAccepted = accepted;
        _onboardingDone = onboardingDone;
        _initialized = true;
      });

      // 考试日期每日上报 + 考前一日祝福（仅在条款已接受且引导已完成时）
      if (accepted && onboardingDone) {
        _scheduleExamTasks();
      }

      // 条款已接受时，触发启动自动检查（仅一次）
      if (accepted && !_startupCheckTriggered) {
        _startupCheckTriggered = true;
        // 延迟触发，确保 UI 已完全构建
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            UpdateService.performStartupCheck(ref);
          }
        });
      }
    }
  }

  /// 引导页结束：关闭覆盖层（key 已由引导页自己写入）
  void _finishOnboarding() {
    if (!mounted) return;
    setState(() => _onboardingDone = true);
    _scheduleExamTasks();
  }

  /// 安排考试相关任务：每日上报考试日期 + 考前一日祝福弹窗
  ///
  /// 仅在条款已接受且引导已完成时执行；多次调用由 [ExamService] 内部幂等去重。
  void _scheduleExamTasks() {
    if (!_termsAccepted || !_onboardingDone) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_termsAccepted || !_onboardingDone) return;
      unawaited(ExamService.syncReport(ref));
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 600), () async {
          if (!mounted) return;
          await ExamService.maybeShowEveBlessing(ref);
        }),
      );
    });
  }

  /// 标记用户已接受条款并持久化
  Future<void> _acceptTerms() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.keyTermsAccepted, true);
    if (mounted) {
      setState(() => _termsAccepted = true);

      // 首次接受条款后，安排考试任务 + 启动自动检查
      _scheduleExamTasks();
      if (!_startupCheckTriggered) {
        _startupCheckTriggered = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            UpdateService.performStartupCheck(ref);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeSettings = ref.watch(themeProvider);
    final router = ref.watch(appRouterProvider);
    // 只有「跟随系统」时才把系统动态色交给主题；选了预设/自定义则绕过动态色
    final useDynamicColor = themeSettings.seedMode == SeedMode.system;
    final seed = themeSettings.effectiveSeed;

    // 考试日期变化（设置/修改）时立即上报最新考试日期（同日改期也会覆盖上报）
    ref.listen(studySettingsProvider, (previous, next) {
      if (previous?.examDate != next.examDate) {
        unawaited(
          Future<void>.delayed(
            Duration.zero,
            () => ExamService.syncReport(ref),
          ),
        );
      }
    });

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return MaterialApp.router(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          // 主题配置（seed 优先于动态色，亮暗共用同一 seed）
          theme: AppTheme.lightTheme(
            useDynamicColor ? lightDynamic : null,
            seed: seed,
          ),
          darkTheme: AppTheme.darkTheme(
            useDynamicColor ? darkDynamic : null,
            seed: seed,
          ),
          themeMode: themeSettings.mode.toThemeMode(),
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
            // 未接受条款时显示条款页面（条款优先于引导页）
            if (!_termsAccepted) {
              return TermsPage(
                onAccepted: _acceptTerms,
              );
            }
            // 首次使用（含老用户升级到本版）展示一次功能指引
            if (!_onboardingDone) {
              return OnboardingPage(onDone: _finishOnboarding);
            }
            return child!;
          },
        );
      },
    );
  }
}
