import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/daily_quote.dart';
import '../../../providers/quote_provider.dart';

/// 首页「一言」紧凑卡片
///
/// 相比 v2 的全屏居中，v3 把它压缩成首屏可见的卡片（min-height 148）：
/// 首屏必须同时露出卡片与倒计时卡（R-06④ / G1）。
/// - 加载中：显示骨架细线与 [LinearProgressIndicator]，卡片高度不跳动
/// - 失败：保留本次会话内最近一次成功的内容；从未成功过则显示兜底文案
class QuoteCard extends ConsumerStatefulWidget {
  const QuoteCard({super.key});

  /// 无网络且无缓存时的兜底文案（不显示错误码）
  static const String fallbackContent = '每天练一句，考场更从容';

  @override
  ConsumerState<QuoteCard> createState() => _QuoteCardState();
}

class _QuoteCardState extends ConsumerState<QuoteCard> {
  /// 最近一次成功获取的一言（会话内缓存，避免请求失败后卡片变空）
  DailyQuote? _lastQuote;

  @override
  Widget build(BuildContext context) {
    final quoteAsync = ref.watch(quoteProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // 成功时更新缓存（build 内不能 setState，直接赋值即可）
    final data = quoteAsync.valueOrNull;
    if (data != null) _lastQuote = data;

    final quote = data ?? _lastQuote;
    final isLoading = quoteAsync.isLoading;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Container(
        constraints: const BoxConstraints(minHeight: 148),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.format_quote,
                  size: 20,
                  color: colorScheme.primary.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 8),
                Text(
                  '一言',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  iconSize: 20,
                  tooltip: '换一条',
                  onPressed: isLoading
                      ? null
                      : () => ref.read(quoteProvider.notifier).fetchQuote(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              quote?.content ?? QuoteCard.fallbackContent,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    quote != null && quote.source.isNotEmpty
                        ? '—— ${quote.source}'
                        : '—— 阿思ICAO助手',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.outline,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
                if (isLoading)
                  const SizedBox(
                    width: 48,
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
