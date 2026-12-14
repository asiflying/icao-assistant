import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_util.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/study_settings_provider.dart';

/// 考试倒计时卡片
///
/// 文案口径（PRD §6.7）：
/// - D > 0：「距考试还有 D 天」
/// - D == 0：「今天考试，加油」
/// - D < 0：「考试已结束 |D| 天」
/// 未设置时显示引导按钮，**不显示 0 天**（PRD §8 空态）。
/// 跨天（含后台回前台）由 [clockProvider] 的跨日刷新驱动，无需重启。
class ExamCountdownCard extends ConsumerWidget {
  const ExamCountdownCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(studySettingsProvider);
    final today = ref.watch(clockProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final examDate = settings.examDate;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: examDate == null
            ? Row(
                children: [
                  Icon(Icons.event_available, color: colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '设置考试日期，开始倒计时',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () => _pickExamDate(context, ref),
                    child: const Text('设置'),
                  ),
                ],
              )
            : Row(
                children: [
                  Icon(Icons.event_available, color: colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _countdownText(examDate, today),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '考试日期 ${DateUtil.formatDate(examDate)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _pickExamDate(context, ref),
                    child: const Text('修改'),
                  ),
                ],
              ),
      ),
    );
  }

  String _countdownText(DateTime examDate, DateTime today) {
    final diff = DateUtil.dayDiff(examDate, today);
    if (diff > 0) return '距考试还有 $diff 天';
    if (diff == 0) return '今天考试，加油';
    return '考试已结束 ${-diff} 天';
  }

  /// 选择考试日期（今日 −1 年 ~ 今日 +3 年）
  Future<void> _pickExamDate(BuildContext context, WidgetRef ref) async {
    final now = DateTime.now();
    final initial = ref.read(studySettingsProvider).examDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: DateTime(now.year + 3, now.month, now.day),
      helpText: '选择考试日期',
    );
    if (picked == null) return;
    await ref.read(studySettingsProvider.notifier).setExamDate(picked);
  }
}
