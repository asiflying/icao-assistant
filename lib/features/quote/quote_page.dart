import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/quote_provider.dart';
import '../../widgets/shared/responsive_layout.dart';
import '../../widgets/shared/empty_state_widget.dart';

/// 一言页面
///
/// 从服务端获取今日一言并居中展示。
/// 支持下拉刷新和 AppBar 刷新按钮。
class QuotePage extends ConsumerWidget {
  const QuotePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quoteAsync = ref.watch(quoteProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('一言'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(quoteProvider.notifier).fetchQuote();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(quoteProvider.notifier).fetchQuote(),
        // 桌面端窗口拉大时约束内容最大宽度并居中，避免文字铺满超宽屏
        child: MaxWidthContent(
          horizontalPadding: 0,
          child: quoteAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(),
            ),
            error: (error, stack) => const EmptyStateWidget(
              icon: Icons.cloud_off,
              message: '获取一言失败',
              subtitle: '请检查网络连接后重试',
            ),
            data: (quote) {
              if (quote == null) {
                return ListView(
                  children: const [
                    SizedBox(height: 200),
                    EmptyStateWidget(
                      icon: Icons.format_quote,
                      message: '暂无今日一言',
                      subtitle: '稍后再来看看吧',
                    ),
                  ],
                );
              }

              final theme = Theme.of(context);
              final colorScheme = theme.colorScheme;

              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 24,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // 引号装饰
                      Icon(
                        Icons.format_quote,
                        size: 48,
                        color: colorScheme.primary.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 16),
                      // 名言内容
                      Text(
                        quote.content,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          // Windows 上全局已把 headlineSmall 归并为 w700(bold)，
                          // 此处显式跟随，确保整段加粗且没有中间字重回退；
                          // 非 Windows 保持原 w500，避免影响 Android/iOS 字重。
                          fontWeight:
                              Platform.isWindows ? FontWeight.bold : FontWeight.w500,
                          height: 1.6,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      // 来源
                      if (quote.source.isNotEmpty)
                        Text(
                          '—— ${quote.source}',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.outline,
                            fontStyle: FontStyle.italic,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      const SizedBox(height: 32),
                      // 日期
                      Text(
                        quote.quoteDate,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.outline.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
