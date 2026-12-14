import 'package:flutter/material.dart';

import '../../../data/models/favorite_folder.dart';

/// 收藏夹列表行
///
/// 展示「名称 + 句数 + ⋮ 菜单（重命名 / 导出 Word / 删除）」。
/// 句子数由调用方传入**有效句数**（已过滤下架句子），
/// 避免列表显示 12 句、点进去只有 10 句的观感问题。
class FolderTile extends StatelessWidget {
  /// 收藏夹
  final FavoriteFolder folder;

  /// 有效句子数
  final int sentenceCount;

  /// 进入详情
  final VoidCallback onTap;

  /// 重命名
  final VoidCallback onRename;

  /// 导出 Word
  final VoidCallback onExport;

  /// 删除
  final VoidCallback onDelete;

  const FolderTile({
    super.key,
    required this.folder,
    required this.sentenceCount,
    required this.onTap,
    required this.onRename,
    required this.onExport,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: colorScheme.primaryContainer,
        child: Icon(Icons.folder_outlined, color: colorScheme.onPrimaryContainer),
      ),
      title: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        sentenceCount == 0 ? '还没有句子' : '$sentenceCount 句',
        style: TextStyle(color: colorScheme.onSurfaceVariant),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        onSelected: (value) {
          switch (value) {
            case 'rename':
              onRename();
            case 'export':
              onExport();
            case 'delete':
              onDelete();
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'rename', child: Text('重命名')),
          PopupMenuItem(value: 'export', child: Text('导出 Word')),
          PopupMenuItem(value: 'delete', child: Text('删除')),
        ],
      ),
      onTap: onTap,
    );
  }
}
