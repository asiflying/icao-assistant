import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../widgets/shared/responsive_layout.dart';

/// 是否还需要展示首次使用指引
///
/// 判定只看 `onboarding_done`：**不用版本号区分** —— 老用户升级到本版
/// 同样会看一次（新功能「收藏夹 / 数据备份」的发现成本太高，值得一次引导），
/// 之后永不再弹。
bool shouldShowOnboarding(SharedPreferences prefs) =>
    prefs.getBool(AppConstants.keyOnboardingDone) != true;

/// 首次使用功能指引（4 页）
///
/// 视觉全部走 `colorScheme`（不引入图片资源）：换主题色/纯黑预设时
/// 引导页跟着变，不会出现"引导页是另一套配色"的割裂感。
/// 完成后写入 [AppConstants.keyOnboardingDone]，由 `app.dart` 关闭覆盖层。
class OnboardingPage extends StatefulWidget {
  /// 引导结束（跳过或看完最后一页）后的回调
  final VoidCallback onDone;

  const OnboardingPage({super.key, required this.onDone});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _controller = PageController();

  /// 当前页索引
  int _index = 0;

  /// 是否正在收尾（防止连点导致重复写盘 / 重复回调）
  bool _finishing = false;

  /// 四页内容：大图标 + 标题 + 一句话（每句都不超过 30 字）
  static const List<_OnboardingSlide> _slides = <_OnboardingSlide>[
    _OnboardingSlide(
      icon: Icons.headphones,
      title: '听音频练听写',
      description: '每句配原文与中文释义，倍速可调',
    ),
    _OnboardingSlide(
      icon: Icons.folder_special_outlined,
      title: '收藏夹整理句子',
      description: '一句可归入多个夹，还能导出 Word',
    ),
    _OnboardingSlide(
      icon: Icons.insights,
      title: '首页与学习统计',
      description: '备考倒计时、学习日历与阶段报告',
    ),
    _OnboardingSlide(
      icon: Icons.upload_file,
      title: '数据备份与迁移',
      description: '导出用户数据，换手机时一键导入',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLast = _index == _slides.length - 1;

    return Scaffold(
      // 覆盖在主界面之上，用主题底色遮蔽底下的页面
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: MaxWidthContent(
          horizontalPadding: 0,
          child: Column(
            children: [
              // 顶部「跳过」：任何一页都能直接进入应用
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: TextButton(
                    onPressed: _finishing ? null : _finish,
                    child: const Text('跳过'),
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (value) => setState(() => _index = value),
                  itemBuilder: (context, index) =>
                      _buildSlide(context, _slides[index]),
                ),
              ),
              _buildDots(colorScheme),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _finishing
                        ? null
                        : (isLast ? _finish : _goNext),
                    child: Text(isLast ? '开始使用' : '下一步'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 单页：大图标 + 标题 + 一句话
  Widget _buildSlide(BuildContext context, _OnboardingSlide slide) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              slide.icon,
              size: 60,
              color: colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            slide.description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// 页码点（当前页为加长的胶囊）
  Widget _buildDots(ColorScheme colorScheme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _slides.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == _index ? 20 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == _index
                  ? colorScheme.primary
                  : colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }

  /// 下一页
  void _goNext() {
    if (_index >= _slides.length - 1) return;
    _controller.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  /// 收尾：先落盘再通知宿主，保证"关掉引导"与"不再显示"是同一件事
  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.keyOnboardingDone, true);
    if (!mounted) return;
    widget.onDone();
  }
}

/// 单页数据（私有：只在引导页内部使用）
class _OnboardingSlide {
  /// 页面大图标
  final IconData icon;

  /// 页面标题
  final String title;

  /// 一句话说明（≤30 字）
  final String description;

  const _OnboardingSlide({
    required this.icon,
    required this.title,
    required this.description,
  });
}
