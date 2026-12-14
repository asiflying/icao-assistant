import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/shared/responsive_layout.dart';
import 'widgets/appearance_section.dart';
import 'widgets/data_backup_section.dart';
import 'widgets/playback_sections.dart';
import 'widgets/study_sections.dart';

/// 设置主页面
///
/// 只做「分组编排」，每组的具体交互落在 `widgets/*_section.dart`，
/// 保证单文件体量可控（架构 D12）。分组顺序（PRD §5.5）：
/// 外观 → 播放模式 → 播放倍速 → 学习与考试 → 导出 → 统计数据 → 数据备份
/// → 关于本应用（「数据备份」是 v3.0.1 修订新增的迁移入口）。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: ListView(
          children: [
            const AppearanceSection(),
            const Divider(height: 1),
            const PlaybackModeSection(),
            const Divider(height: 1),
            const PlaybackSpeedSection(),
            const Divider(height: 1),
            const StudyExamSection(),
            const Divider(height: 1),
            const ExportScopeSection(),
            const Divider(height: 1),
            const StatsDataSection(),
            const Divider(height: 1),
            const DataBackupSection(),
            const Divider(height: 1),
            // 关于本应用入口（二级页，底部导航自动隐藏）
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('关于本应用'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/about'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
