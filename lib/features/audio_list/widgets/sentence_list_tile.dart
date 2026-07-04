import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../data/models/sentence_model.dart';

/// 句子列表项组件
///
/// 使用 ListTile 展示英文原文（最多2行）和等级标签。
/// 点击后跳转到播放详情页。
class SentenceListTile extends StatelessWidget {
  /// 句子数据
  final Sentence sentence;

  /// 在排序列表中的索引
  final int index;

  /// 是否为当前播放项
  final bool isPlaying;

  const SentenceListTile({
    super.key,
    required this.sentence,
    required this.index,
    this.isPlaying = false,
  });

  /// 获取等级对应的颜色
  Color _getLevelColor(int level, ColorScheme colorScheme) {
    switch (level) {
      case 2:
        return Colors.blue;
      case 3:
        return Colors.orange;
      case 4:
        return Colors.red;
      default:
        return colorScheme.outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final levelColor = _getLevelColor(sentence.level, colorScheme);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isPlaying
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest,
        child: Text(
          '${index + 1}',
          style: TextStyle(
            color: isPlaying
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      title: Text(
        sentence.englishText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isPlaying ? colorScheme.primary : null,
          fontWeight: isPlaying ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: levelColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                sentence.levelLabel,
                style: TextStyle(
                  color: levelColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (isPlaying)
              Icon(
                Icons.volume_up,
                size: 14,
                color: colorScheme.primary,
              ),
          ],
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        context.push('/detail/$index');
      },
    );
  }
}
