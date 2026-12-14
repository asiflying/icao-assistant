import 'package:flutter/material.dart';

/// 报告单屏卡片
///
/// 一屏只讲一件事：eyebrow（小标签）→ headline（大数字/主结论）→
/// title（解释）→ caption（补充）。所有颜色来自 [ColorScheme]。
class ReportSlide extends StatelessWidget {
  /// 小标签（如「总学习时长」）
  final String eyebrow;

  /// 主结论 / 大数字
  final String headline;

  /// 解释性标题
  final String title;

  /// 补充说明
  final String caption;

  const ReportSlide({
    super.key,
    required this.eyebrow,
    required this.headline,
    required this.title,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                headline,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 16),
              Text(title, style: theme.textTheme.titleMedium),
              const Spacer(),
              Text(
                caption,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
