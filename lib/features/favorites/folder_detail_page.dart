import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/format_util.dart';
import '../../data/models/favorite_folder.dart';
import '../../data/models/sentence_model.dart';
import '../../providers/folders_provider.dart';
import '../../providers/stats_provider.dart';
import '../../widgets/shared/empty_state_widget.dart';
import '../../widgets/shared/responsive_layout.dart';
import 'widgets/export_result_dialog.dart';
import 'widgets/folder_delete_dialog.dart';
import 'widgets/folder_edit_dialog.dart';

/// 二级界面：收藏夹详情
///
/// 交互：
/// - 长按拖拽重排（松手即持久化），顺序即用户自定义顺序
/// - 「一键按编号 / 按等级」重排，可撤销（SnackBar action）
/// - AppBar「导出」把夹内句子导出为 .docx（空夹拦截）
/// - 点击某句进入 `/detail/:index?source=folder&folder=<id>`，
///   索引口径 = 夹内位置，与播放器完全一致
class FolderDetailPage extends ConsumerStatefulWidget {
  /// 收藏夹 ID
  final String folderId;

  const FolderDetailPage({super.key, required this.folderId});

  @override
  ConsumerState<FolderDetailPage> createState() => _FolderDetailPageState();
}

class _FolderDetailPageState extends ConsumerState<FolderDetailPage> {
  /// 是否正在导出（导出期间按钮转圈并禁用，防重复触发）
  bool _isExporting = false;

  @override
  Widget build(BuildContext context) {
    final foldersState = ref.watch(favoritesProvider);
    final folder = foldersState.folderOf(widget.folderId);
    // 有效句子（已过滤下架句子），与播放列表同源
    final sentences = ref.watch(folderSentencesProvider(widget.folderId));

    if (folder == null) {
      // 夹在别处被删除时（如从列表页删除后返回），给出安全兜底
      return Scaffold(
        appBar: AppBar(title: const Text('收藏夹')),
        body: const EmptyStateWidget(
          icon: Icons.folder_off_outlined,
          message: '收藏夹已不存在',
          subtitle: '可能已被删除',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${folder.name} (${sentences.length})'),
        actions: [
          IconButton(
            icon: _isExporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.file_download_outlined),
            tooltip: '导出 Word',
            onPressed: sentences.isEmpty || _isExporting
                ? null
                : () => _export(folder),
          ),
          PopupMenuButton<String>(
            tooltip: '更多操作',
            onSelected: (value) {
              switch (value) {
                case 'rename':
                  _rename(folder);
                case 'delete':
                  _delete(folder, sentences.length);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'rename', child: Text('重命名')),
              PopupMenuItem(value: 'delete', child: Text('删除收藏夹')),
            ],
          ),
        ],
      ),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: Column(
          children: [
            _buildHeader(context, sentences.length),
            Divider(
              height: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            Expanded(
              child: sentences.isEmpty
                  ? _buildEmpty()
                  : ReorderableListView.builder(
                      itemCount: sentences.length,
                      onReorderItem: (oldIndex, newIndex) {
                        ref
                            .read(favoritesProvider.notifier)
                            .reorder(widget.folderId, oldIndex, newIndex);
                      },
                      itemBuilder: (context, index) {
                        final sentence = sentences[index];
                        return _FolderSentenceTile(
                          key: ValueKey<int>(sentence.blueBookOrder),
                          sentence: sentence,
                          index: index,
                          folderId: widget.folderId,
                          onRemove: () => ref
                              .read(favoritesProvider.notifier)
                              .removeSentence(widget.folderId, sentence.blueBookOrder),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// 头部：句数说明 + 一键重排按钮
  Widget _buildHeader(BuildContext context, int count) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count 句 · 自定义顺序',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: count == 0 ? null : () => _sortBy(SortMode.blueBook),
            child: const Text('一键按编号'),
          ),
          TextButton(
            onPressed: count == 0 ? null : () => _sortBy(SortMode.level),
            child: const Text('一键按等级'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const EmptyStateWidget(
          icon: Icons.playlist_add,
          message: '此收藏夹还没有句子',
          subtitle: '在播放页面点击星标，把句子加入这个收藏夹',
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () => context.go('/audio'),
          child: const Text('去听音频'),
        ),
      ],
    );
  }

  /// 一键重排（可撤销）
  Future<void> _sortBy(SortMode mode) async {
    final oldOrder =
        await ref.read(favoritesProvider.notifier).sortBy(widget.folderId, mode);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已按${mode.label}重排'),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => ref
                .read(favoritesProvider.notifier)
                .restoreOrder(widget.folderId, oldOrder),
          ),
        ),
      );
  }

  /// 导出 Word
  Future<void> _export(FavoriteFolder folder) async {
    await FolderExporter.export(
      context,
      ref,
      folder,
      onBusy: (busy) {
        if (mounted) setState(() => _isExporting = busy);
      },
    );
  }

  Future<void> _rename(FavoriteFolder folder) async {
    final name = await FolderEditDialog.show(
      context,
      initialName: folder.name,
      title: '重命名收藏夹',
    );
    if (name == null) return;
    await ref.read(favoritesProvider.notifier).rename(folder.id, name);
  }

  Future<void> _delete(FavoriteFolder folder, int sentenceCount) async {
    final confirmed = await FolderDeleteDialog.show(
      context,
      folder: folder,
      sentenceCount: sentenceCount,
    );
    if (!confirmed) return;
    await ref.read(favoritesProvider.notifier).remove(folder.id);
    if (!mounted) return;
    context.pop();
  }
}

/// 夹内单个句子行
///
/// 独立成 [ConsumerWidget]：收听次数逐行监听，
/// 某句计次变化不会重建整个列表。
class _FolderSentenceTile extends ConsumerWidget {
  final Sentence sentence;
  final int index;
  final String folderId;
  final VoidCallback onRemove;

  const _FolderSentenceTile({
    super.key,
    required this.sentence,
    required this.index,
    required this.folderId,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final playCount = ref.watch(
      sentencePlayCountProvider(sentence.blueBookOrder),
    );

    return ListTile(
      leading: ReorderableDelayedDragStartListener(
        index: index,
        child: Icon(Icons.drag_handle, color: colorScheme.outline),
      ),
      title: Text(
        '${index + 1}. ${sentence.englishText}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${FormatUtil.playCount(playCount)} · ${sentence.levelLabel}',
        style: TextStyle(color: colorScheme.onSurfaceVariant),
      ),
      trailing: IconButton(
        icon: const Icon(Icons.playlist_remove),
        tooltip: '移出收藏夹',
        onPressed: onRemove,
      ),
      onTap: () => context.push(
        '/detail/$index?source=folder&folder=$folderId',
      ),
    );
  }
}
