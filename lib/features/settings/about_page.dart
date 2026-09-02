import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../services/update_service.dart';
import '../../widgets/shared/responsive_layout.dart';

/// 应用相关链接常量
class _Links {
  _Links._();

  /// GitHub 开源地址
  static const String github = 'https://github.com/asiflying/icao-assistant';

  /// 官网（国内下载）链接
  static const String officialSite = 'https://mp.weixin.qq.com/s/JZ6Ex7ymEVCZB4Yf2rpOCA';

  /// 分享文本
  static const String shareText = '阿思ICAO助手 - 你的航空英语学习好帮手！\n';
}

/// 关于本应用二级页面
///
/// 页面结构（参考标准"关于"页面样式）：
/// - 顶部 AppBar：返回箭头 + "关于" + 分享按钮
/// - 头部：应用图标（真实 Logo）+ 应用名称 + 版本号
/// - 列表：
///   - 开源代码（GitHub）→ 跳转浏览器
///   - 使用协议 → 应用内页
///   - 官网 → 跳转浏览器
///   - 历史公告 → 应用内页
///   - 关注和支持开发者 → 跳转浏览器（官网）
///   - 意见反馈 → 应用内页
///   - 导出日志
///   - 分享
class AboutPage extends ConsumerStatefulWidget {
  const AboutPage({super.key});

  @override
  ConsumerState<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<AboutPage> {
  /// 当前版本号
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  /// 加载当前版本号
  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _version = info.version;
      });
    }
  }

  /// 使用系统浏览器打开指定链接
  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    // 不用 canLaunchUrl（部分设备返回 false 但 launchUrl 能正常打开），直接尝试
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开链接')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('打开链接失败: $e')),
        );
      }
    }
  }

  /// 调用系统分享面板分享应用
  Future<void> _shareApp() async {
    final box = context.findRenderObject() as RenderBox?;
    try {
      await Share.share(
        '${_Links.shareText}下载：${_Links.officialSite}',
        subject: AppConstants.appName,
        sharePositionOrigin:
            box != null ? box.localToGlobal(Offset.zero) & box.size : null,
      );
    } catch (e) {
      await Clipboard.setData(const ClipboardData(
        text: '${_Links.shareText}${_Links.officialSite}',
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('分享失败，链接已复制到剪贴板')),
        );
      }
    }
  }

  /// 导出日志（占位实现：将日志导出信息复制到剪贴板）
  Future<void> _exportLogs() async {
    final info = await PackageInfo.fromPlatform();
    final log =
        '应用：${AppConstants.appName}\n版本：${info.version}+${info.buildNumber}\n包名：${info.packageName}';
    await Clipboard.setData(ClipboardData(text: log));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('日志信息已复制到剪贴板，请通过意见反馈发送给我们')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('关于'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: '分享',
            onPressed: _shareApp,
          ),
        ],
      ),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: ListView(
          children: [
            const SizedBox(height: 32),
            // ===== 头部：应用图标（真实 Logo）+ 名称 + 版本号 =====
            Center(
              child: Column(
                children: [
                  // 应用图标（使用 assets 中的真实 Logo）
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      'assets/images/app_logo.png',
                      width: 96,
                      height: 96,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // 应用名称
                  Text(
                    AppConstants.appName,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  // 版本号
                  if (_version.isNotEmpty)
                    Text(
                      'v$_version',
                      style: TextStyle(
                        color: colorScheme.outline,
                        fontSize: 14,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // ===== 检查更新（移植自 v1.1.0 设置页） =====
            ListTile(
              leading: const Icon(Icons.system_update),
              title: const Text('检查更新'),
              subtitle: _version.isNotEmpty ? Text('当前版本 v$_version') : null,
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                UpdateService.manualCheckUpdate(context, ref);
              },
            ),
            const Divider(height: 1),

            // ===== 列表项 =====
            _buildListTile(
              context: context,
              icon: Icons.code,
              title: '开源代码',
              onTap: () => _launchUrl(_Links.github),
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.description,
              title: '使用协议',
              onTap: () => context.push('/user-agreement'),
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.language,
              title: '官网',
              onTap: () => _launchUrl(_Links.officialSite),
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.history,
              title: '历史公告',
              onTap: () => context.push('/announcements/history'),
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.favorite,
              title: '关注和支持开发者',
              onTap: () => _launchUrl(_Links.officialSite),
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.feedback_outlined,
              title: '意见反馈',
              onTap: () => context.push('/feedback'),
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.upload_file_outlined,
              title: '导出日志',
              onTap: _exportLogs,
            ),
            const Divider(height: 1),
            _buildListTile(
              context: context,
              icon: Icons.share,
              title: '分享',
              onTap: _shareApp,
            ),
            const SizedBox(height: 16),
            // 底部官网链接
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                '官网下载：${_Links.officialSite}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.outline,
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// 构建标准列表项
  Widget _buildListTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
