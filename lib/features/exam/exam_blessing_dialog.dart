import 'package:flutter/material.dart';

/// 考前祝福弹窗
///
/// 在考试前一天首次打开软件时展示，内容来自后台自定义祝福语（离线回落默认文案）。
class ExamBlessingDialog extends StatelessWidget {
  /// 祝福语内容
  final String message;

  const ExamBlessingDialog({super.key, required this.message});

  /// 显示弹窗
  static Future<void> show(BuildContext context, {required String message}) {
    return showDialog<void>(
      context: context,
      builder: (context) => ExamBlessingDialog(message: message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      icon: Icon(
        Icons.auto_awesome_outlined,
        size: 32,
        color: colorScheme.primary,
      ),
      title: const Text('考前祝福'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(height: 1.6),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('收下祝福'),
        ),
      ],
    );
  }
}
