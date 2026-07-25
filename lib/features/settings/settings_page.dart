import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/sentence_model.dart';
import '../../providers/settings_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/update_service.dart';
import '../../widgets/shared/responsive_layout.dart';

/// 设置页面
///
/// 包含五个设置区域：
/// 1. 关于（检查更新 + 当前版本号）
/// 2. 主题模式（跟随系统/浅色/深色）
/// 3. 播放模式（自动播放下一句/连续循环/播放完暂停）
/// 4. 播放倍速（0.8x/1.0x/1.2x/1.5x）
/// 5. 更多（用户协议/历史公告/关注开发者/意见反馈）
///
/// 所有设置即时生效（Riverpod 自动通知相关 Provider）。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  /// 当前版本号
  String _currentVersion = '';

  @override
  void initState() {
    super.initState();
    _loadVersionInfo();
  }

  /// 加载当前版本号
  Future<void> _loadVersionInfo() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _currentVersion = packageInfo.version;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
      ),
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免控件铺满超宽屏
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: ListView(
          children: [
            // ===== 关于（检查更新） =====
            _buildSectionHeader(context, '关于'),
            _buildAboutSection(context),
            const Divider(),

            // ===== 主题模式 =====
            _buildSectionHeader(context, '外观'),
            _buildThemeSection(context, ref, themeMode),
            const Divider(),

            // ===== 播放模式 =====
            _buildSectionHeader(context, '播放模式'),
            _buildPlayModeSection(context, ref, settings.playMode),
            const Divider(),

            // ===== 播放倍速 =====
            _buildSectionHeader(context, '播放倍速'),
            _buildSpeedSection(context, ref, settings.speed),
            const Divider(),

            // ===== 更多 =====
            _buildSectionHeader(context, '更多'),
            _buildMoreSection(context),
          ],
        ),
      ),
    );
  }

  /// 构建分区标题
  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  /// 关于区域（检查更新）
  Widget _buildAboutSection(BuildContext context) {
    return Column(
      children: [
        // 检查更新
        ListTile(
          leading: const Icon(Icons.system_update),
          title: const Text('检查更新'),
          subtitle: _currentVersion.isNotEmpty
              ? Text('当前版本 v$_currentVersion')
              : null,
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            UpdateService.manualCheckUpdate(context, ref);
          },
        ),
      ],
    );
  }

  /// 主题模式设置区域
  Widget _buildThemeSection(
    BuildContext context,
    WidgetRef ref,
    ThemeModePreference currentMode,
  ) {
    return RadioGroup<ThemeModePreference>(
      groupValue: currentMode,
      onChanged: (value) {
        if (value != null) {
          ref.read(themeProvider.notifier).setMode(value);
        }
      },
      child: Column(
        children: ThemeModePreference.values.map((mode) {
          return RadioListTile<ThemeModePreference>(
            value: mode,
            title: Text(mode.label),
            secondary: Icon(_getThemeIcon(mode)),
          );
        }).toList(),
      ),
    );
  }

  /// 获取主题模式图标
  IconData _getThemeIcon(ThemeModePreference mode) {
    switch (mode) {
      case ThemeModePreference.system:
        return Icons.brightness_auto;
      case ThemeModePreference.light:
        return Icons.light_mode;
      case ThemeModePreference.dark:
        return Icons.dark_mode;
    }
  }

  /// 播放模式设置区域
  Widget _buildPlayModeSection(
    BuildContext context,
    WidgetRef ref,
    PlayMode currentMode,
  ) {
    return RadioGroup<PlayMode>(
      groupValue: currentMode,
      onChanged: (value) {
        if (value != null) {
          ref.read(settingsProvider.notifier).setPlayMode(value);
        }
      },
      child: Column(
        children: PlayMode.values.map((mode) {
          return RadioListTile<PlayMode>(
            value: mode,
            title: Text(mode.label),
            secondary: Icon(_getPlayModeIcon(mode)),
          );
        }).toList(),
      ),
    );
  }

  /// 获取播放模式图标
  IconData _getPlayModeIcon(PlayMode mode) {
    switch (mode) {
      case PlayMode.autoNext:
        return Icons.playlist_play;
      case PlayMode.loopCurrent:
        return Icons.repeat_one;
      case PlayMode.pauseAfter:
        return Icons.pause_circle_outline;
    }
  }

  /// 播放倍速设置区域
  Widget _buildSpeedSection(
    BuildContext context,
    WidgetRef ref,
    double currentSpeed,
  ) {
    return RadioGroup<double>(
      groupValue: currentSpeed,
      onChanged: (value) {
        if (value != null) {
          ref.read(settingsProvider.notifier).setSpeed(value);
        }
      },
      child: Column(
        children: AppConstants.availableSpeeds.map((speed) {
          return RadioListTile<double>(
            value: speed,
            title: Text('${speed}x'),
            secondary: const Icon(Icons.speed),
          );
        }).toList(),
      ),
    );
  }

  /// 更多区域（用户协议/历史公告/关注开发者/意见反馈）
  Widget _buildMoreSection(BuildContext context) {
    return Column(
      children: [
        // 用户协议
        ListTile(
          leading: const Icon(Icons.description),
          title: const Text('用户协议'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/user-agreement'),
        ),
        // 历史公告
        ListTile(
          leading: const Icon(Icons.history),
          title: const Text('历史公告'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/announcements/history'),
        ),
        // 关注和支持开发者
        ListTile(
          leading: const Icon(Icons.favorite),
          title: const Text('关注和支持开发者'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showDeveloperDialog(context),
        ),
        // 意见反馈
        ListTile(
          leading: const Icon(Icons.feedback),
          title: const Text('意见反馈'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/feedback'),
        ),
      ],
    );
  }

  /// 显示关注开发者对话框
  void _showDeveloperDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('关注开发者'),
          content: const Text(
            '微信公众号：阿思也会飞\n\n感谢您的支持！',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('知道了'),
            ),
          ],
        );
      },
    );
  }
}
