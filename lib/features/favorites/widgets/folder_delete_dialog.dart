import 'package:flutter/material.dart';

import '../../../data/models/favorite_folder.dart';

/// 删除收藏夹二次确认
///
/// 文案必须包含收藏夹名与句数，并用 `colorScheme.error` 标示不可撤销，
/// 让用户在点「删除」前明确知道后果（R-01④）。
class FolderDeleteDialog extends StatelessWidget {
  /// 待删除的收藏夹
  final FavoriteFolder folder;

  /// 有效句子数（用于文案）
  final int sentenceCount;

  const FolderDeleteDialog({
    super.key,
    required this.folder,
    required this.sentenceCount,
  });

  /// 显示对话框；确认删除返回 true
  static Future<bool> show(
    BuildContext context, {
    required FavoriteFolder folder,
    required int sentenceCount,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) =>
          FolderDeleteDialog(folder: folder, sentenceCount: sentenceCount),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: const Text('删除收藏夹'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('「${folder.name}」共 $sentenceCount 句，删除后这些收藏关系将丢失。'),
          const SizedBox(height: 12),
          Text(
            '此操作不可撤销。',
            style: TextStyle(color: colorScheme.error),
          ),
        ],
      ),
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
          child: const Text('删除'),
        ),
      ],
    );
  }
}
