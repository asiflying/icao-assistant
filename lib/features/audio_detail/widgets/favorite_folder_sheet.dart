import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/sentence_model.dart';
import '../../../providers/folders_provider.dart';
import '../../favorites/widgets/folder_edit_dialog.dart';

/// 播放页星标 → 收藏夹选择器（BottomSheet）
///
/// R-02 语义：一句可同时属于多个收藏夹，因此这里是**复选**语义，
/// 勾选即时生效（不需要「完成」才提交），「完成」只负责关闭。
/// 新建收藏夹后自动勾选当前句。
class FavoriteFolderSheet extends ConsumerWidget {
  /// 当前播放的句子
  final Sentence sentence;

  const FavoriteFolderSheet({super.key, required this.sentence});

  /// 弹出选择器
  static Future<void> show(BuildContext context, Sentence sentence) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => FavoriteFolderSheet(sentence: sentence),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(favoritesProvider);
    final order = sentence.blueBookOrder;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '加入收藏夹',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final folder in state.folders)
                    CheckboxListTile(
                      value: folder.sentenceIds.contains(order),
                      title: Text(folder.name),
                      subtitle: Text('${folder.sentenceIds.length} 句'),
                      onChanged: (checked) {
                        ref
                            .read(favoritesProvider.notifier)
                            .toggleSentence(folder.id, order);
                      },
                    ),
                  ListTile(
                    leading: const Icon(Icons.create_new_folder_outlined),
                    title: const Text('新建收藏夹'),
                    onTap: () => _createFolder(context, ref, order),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('完成'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 新建收藏夹并把当前句放进去（创建即勾选）
  Future<void> _createFolder(
    BuildContext context,
    WidgetRef ref,
    int order,
  ) async {
    final name = await FolderEditDialog.show(context);
    if (name == null) return;
    await ref.read(favoritesProvider.notifier).create(
          name,
          sentenceIds: <int>[order],
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已新建收藏夹并收藏'),
          duration: Duration(milliseconds: 1200),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
