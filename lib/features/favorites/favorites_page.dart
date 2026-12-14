import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/favorite_folder.dart';
import '../../providers/folders_provider.dart';
import '../../widgets/shared/empty_state_widget.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/export_result_dialog.dart';
import 'widgets/folder_delete_dialog.dart';
import 'widgets/folder_edit_dialog.dart';
import 'widgets/folder_tile.dart';

/// 二级界面：收藏夹列表
///
/// v3 起「收藏」从单一集合升级为多收藏夹：
/// - AppBar 新建；每行 ⋮ 菜单支持重命名 / 导出 Word / 删除
/// - 点击进入 `/favorites/:folderId` 详情（拖拽排序 + 导出）
/// - 用户删光全部收藏夹后显示空态引导（不再自动重建默认夹，R-01⑤）
class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foldersState = ref.watch(favoritesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('收藏夹'),
        actions: [
          IconButton(
            icon: const Icon(Icons.create_new_folder_outlined),
            tooltip: '新建收藏夹',
            onPressed: () => _createFolder(context, ref),
          ),
        ],
      ),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: foldersState.isLoaded
            ? _buildList(context, ref, foldersState.folders)
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    WidgetRef ref,
    List<FavoriteFolder> folders,
  ) {
    if (folders.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 72),
          const EmptyStateWidget(
            icon: Icons.folder_outlined,
            message: '还没有收藏夹',
            subtitle: '新建收藏夹，把句子按主题整理起来',
          ),
          const SizedBox(height: 8),
          Center(
            child: FilledButton.icon(
              onPressed: () => _createFolder(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('新建收藏夹'),
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      itemCount: folders.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final folder = folders[index];
        // 复用详情页同一份列表，保证「列表显示句数 = 点进去的句数」
        final count = ref.watch(folderSentencesProvider(folder.id)).length;
        return FolderTile(
          folder: folder,
          sentenceCount: count,
          onTap: () => context.push('/favorites/${folder.id}'),
          onRename: () => _renameFolder(context, ref, folder),
          onExport: () => FolderExporter.export(context, ref, folder),
          onDelete: () => _deleteFolder(context, ref, folder, count),
        );
      },
    );
  }

  /// 新建收藏夹（创建后停留在列表页）
  Future<void> _createFolder(BuildContext context, WidgetRef ref) async {
    final name = await FolderEditDialog.show(context);
    if (name == null) return;
    final folder = await ref.read(favoritesProvider.notifier).create(name);
    if (!context.mounted) return;
    _showSnackBar(context, '已创建「${folder.name}」');
  }

  Future<void> _renameFolder(
    BuildContext context,
    WidgetRef ref,
    FavoriteFolder folder,
  ) async {
    final name = await FolderEditDialog.show(
      context,
      initialName: folder.name,
      title: '重命名收藏夹',
    );
    if (name == null) return;
    await ref.read(favoritesProvider.notifier).rename(folder.id, name);
    if (!context.mounted) return;
    final renamed = ref.read(favoritesProvider).folderOf(folder.id);
    _showSnackBar(context, '已重命名为「${renamed?.name ?? name}」');
  }

  Future<void> _deleteFolder(
    BuildContext context,
    WidgetRef ref,
    FavoriteFolder folder,
    int sentenceCount,
  ) async {
    final confirmed = await FolderDeleteDialog.show(
      context,
      folder: folder,
      sentenceCount: sentenceCount,
    );
    if (!confirmed) return;
    await ref.read(favoritesProvider.notifier).remove(folder.id);
    if (!context.mounted) return;
    _showSnackBar(context, '已删除「${folder.name}」');
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1200),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
