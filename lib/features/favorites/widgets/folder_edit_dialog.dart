import 'package:flutter/material.dart';

import '../../../core/constants/stats_constants.dart';

/// 收藏夹名称编辑对话框（新建 / 重命名共用）
///
/// 校验：去首尾空格后长度 1–20；空名不允许保存（重名去重由 notifier 负责）。
class FolderEditDialog extends StatefulWidget {
  /// 重命名时的原名；为空表示新建
  final String? initialName;

  /// 对话框标题
  final String title;

  const FolderEditDialog({super.key, this.initialName, this.title = '新建收藏夹'});

  /// 显示对话框；返回用户输入的名称，取消返回 null
  static Future<String?> show(
    BuildContext context, {
    String? initialName,
    String title = '新建收藏夹',
  }) {
    return showDialog<String>(
      context: context,
      builder: (context) => FolderEditDialog(
        initialName: initialName,
        title: title,
      ),
    );
  }

  @override
  State<FolderEditDialog> createState() => _FolderEditDialogState();
}

class _FolderEditDialogState extends State<FolderEditDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName ?? '');
    // 预填原名时把光标放到末尾，方便直接改
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.length < StatsConstants.minFolderNameLength) {
      setState(() => _errorText = '请输入收藏夹名称');
      return;
    }
    if (name.length > StatsConstants.maxFolderNameLength) {
      setState(() => _errorText =
          '名称最多 ${StatsConstants.maxFolderNameLength} 个字符');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: StatsConstants.maxFolderNameLength,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: '名称',
          hintText: '如：陆空通话',
          errorText: _errorText,
        ),
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}
