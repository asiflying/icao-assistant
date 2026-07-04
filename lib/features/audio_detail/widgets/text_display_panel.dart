import 'package:flutter/material.dart';

/// 英文文本展示面板
///
/// 占据屏幕上方约 1/3 高度，居中显示英文原文，可滚动防止超长文本溢出。
class EnglishTextPanel extends StatelessWidget {
  /// 英文原文
  final String text;

  /// 是否正在加载
  final bool isLoading;

  const EnglishTextPanel({
    super.key,
    required this.text,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      color: colorScheme.primaryContainer.withValues(alpha: 0.3),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                child: Text(
                  text,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
      ),
    );
  }
}

/// 中文文本展示面板
///
/// 居中显示中文释义，可滚动防止超长文本溢出。
class ChineseTextPanel extends StatelessWidget {
  /// 中文释义
  final String text;

  const ChineseTextPanel({
    super.key,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      color: colorScheme.secondaryContainer.withValues(alpha: 0.3),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Text(
            text,
            style: theme.textTheme.titleLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
