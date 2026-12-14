import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/date_util.dart';
import '../../../data/models/favorite_folder.dart';
import '../../../data/models/study_settings.dart';
import '../../../providers/folders_provider.dart';
import '../../../providers/sentence_list_provider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/study_settings_provider.dart';
// 跨 feature 引用「导出结果弹窗」：这是导出动作的统一反馈 UI，
// 复制一份会出现两套文案/两处修 bug，故直接复用收藏夹页的实现。
import '../../favorites/widgets/export_result_dialog.dart';
import 'appearance_section.dart';

/// 学习与考试分组：考试日期 / 复习阶段区间 / 学习统计入口
class StudyExamSection extends ConsumerWidget {
  const StudyExamSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(studySettingsProvider);
    final examDate = settings.examDate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '学习与考试'),
        ListTile(
          leading: const Icon(Icons.event_available),
          title: const Text('考试日期'),
          subtitle: Text(
            examDate == null ? '未设置' : DateUtil.formatDate(examDate),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _pickExamDate(context, ref),
        ),
        ListTile(
          leading: const Icon(Icons.date_range),
          title: const Text('复习阶段区间'),
          subtitle: Text(settings.stageLabel),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _pickStage(context, ref),
        ),
        if (settings.hasStage)
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('开始新阶段'),
            subtitle: const Text('默认重置为今日 ~ 今日 + 90 天'),
            onTap: () => ref.read(studySettingsProvider.notifier).newStage(),
          ),
        ListTile(
          leading: const Icon(Icons.insights),
          title: const Text('学习统计'),
          subtitle: const Text('今日 / 近 7 天 / 本复习阶段'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/stats'),
        ),
      ],
    );
  }

  /// 选择考试日期（今日 −1 年 ~ 今日 +3 年）
  Future<void> _pickExamDate(BuildContext context, WidgetRef ref) async {
    final now = DateUtil.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: ref.read(studySettingsProvider).examDate ?? now,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: DateTime(now.year + 3, now.month, now.day),
      helpText: '选择考试日期',
    );
    if (picked == null) return;
    await ref.read(studySettingsProvider.notifier).setExamDate(picked);
  }

  /// 选择复习阶段区间（先开始日、再结束日）
  Future<void> _pickStage(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(studySettingsProvider);
    final now = DateUtil.today;
    final lastDate = DateTime(now.year + 3, 12, 31);

    final start = await showDatePicker(
      context: context,
      initialDate: settings.stageStart ?? now,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: lastDate,
      helpText: '选择阶段开始日',
    );
    if (start == null || !context.mounted) return;

    final end = await showDatePicker(
      context: context,
      initialDate: settings.stageEnd ?? DateUtil.addDays(start, 90),
      firstDate: start,
      lastDate: lastDate,
      helpText: '选择阶段结束日',
    );
    if (end == null) return;
    if (!context.mounted) return;

    if (DateUtil.dayDiff(end, start) < 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('结束日期不能早于开始日期'),
            duration: Duration(milliseconds: 1400),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    await ref.read(studySettingsProvider.notifier).setStage(start, end);
  }
}

/// 导出分组：导出内容范围（仅中文 / 仅英文 / 中英对照）
class ExportScopeSection extends ConsumerWidget {
  const ExportScopeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(studySettingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '导出'),
        RadioGroup<ExportScope>(
          groupValue: settings.exportScope,
          onChanged: (value) {
            if (value != null) {
              ref.read(studySettingsProvider.notifier).setExportScope(value);
            }
          },
          child: Column(
            children: ExportScope.values.map((scope) {
              return RadioListTile<ExportScope>(
                value: scope,
                title: Text(scope.label),
                subtitle: Text(scope.description),
                secondary: const Icon(Icons.description_outlined),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: FilledButton.tonalIcon(
            onPressed: () => _pickFolderAndExport(context, ref),
            icon: const Icon(Icons.ios_share),
            label: const Text('导出收藏夹 Word'),
          ),
        ),
      ],
    );
  }

  /// 选择收藏夹并导出为 Word（复用收藏夹页同一套导出实现）
  ///
  /// 为什么放在这里：用户反馈"导出藏在收藏夹页的三点菜单里找不到"，
  /// 所以在设置页的导出分组下给一个显式按钮，导出范围单选就在上方，
  /// 用户能一眼看到「选范围 → 点导出」的完整链路。
  Future<void> _pickFolderAndExport(BuildContext context, WidgetRef ref) async {
    // 用户可能从未打开过收藏夹页，此时数据仍在异步读盘：先等一次，
    // 否则会把「还没读完」误判成「没有收藏夹」。
    await ref.read(favoritesProvider.notifier).ensureLoaded();
    if (!context.mounted) return;
    final folders = ref.read(favoritesProvider).folders;
    // 有效句数：与收藏夹列表/详情页同源口径（句子已下架则不计）
    final sentences = ref.read(sentenceListProvider).sentences;
    final knownOrders = <int>{
      for (final sentence in sentences) sentence.blueBookOrder,
    };
    int validCount(FavoriteFolder folder) =>
        folder.sentenceIds.where(knownOrders.contains).length;

    if (folders.isEmpty) {
      _toast(context, '还没有可导出的收藏夹');
      return;
    }
    final exportable =
        folders.where((folder) => validCount(folder) > 0).toList();
    if (exportable.isEmpty) {
      _toast(context, '还没有可导出的收藏夹');
      return;
    }

    final picked = await showDialog<FavoriteFolder>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择要导出的收藏夹'),
        children: [
          // 列出全部收藏夹（按创建时间升序 = 用户看到的顺序）；
          // 空夹仍展示但点击只给提示，避免走进"必然失败"的导出流程
          for (final folder in folders)
            SimpleDialogOption(
              onPressed: () {
                if (validCount(folder) == 0) {
                  _toast(context, '「${folder.name}」还没有句子');
                  return;
                }
                Navigator.of(context).pop(folder);
              },
              child: Row(
                children: [
                  Icon(
                    Icons.folder_outlined,
                    size: 20,
                    color: validCount(folder) == 0
                        ? Theme.of(context).colorScheme.outline
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(folder.name)),
                  Text(
                    '${validCount(folder)} 句',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
            child: Text(
              '导出范围：${ref.read(studySettingsProvider).exportScope.label}',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    // FolderExporter 内部：读全量句子 + 导出范围 → ExportService.exportFolder
    // → 弹结果对话框（含重试），与收藏夹页行为完全一致
    await FolderExporter.export(context, ref, picked);
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1600),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

/// 统计数据分组：清除统计数据（仅清统计，收藏夹与偏好不受影响）
class StatsDataSection extends ConsumerWidget {
  const StatsDataSection({super.key});

  /// 清除确认文案（PRD §10 指定口径）
  static const String confirmMessage =
      '此操作不可撤销。将清除全部学习统计（听力时长、进入次数、听取句数、单句收听次数），'
      '收藏夹与偏好设置不受影响。';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsGroupHeader(title: '统计数据'),
        ListTile(
          leading: Icon(Icons.delete_outline, color: colorScheme.error),
          title: Text('清除统计数据', style: TextStyle(color: colorScheme.error)),
          subtitle: const Text('只清除学习统计，不影响收藏夹与设置'),
          onTap: () => _confirmClear(context, ref),
        ),
      ],
    );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清除统计数据'),
        content: const Text(confirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(statsProvider.notifier).clearAll();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已清除统计数据'),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
