import 'package:flutter/material.dart';

import '../../data/models/announcement.dart';

/// 公告弹窗组件
///
/// 展示单条公告内容，用户点击"朕已阅"后关闭并标记已读。
/// 弹窗不可通过点击外部关闭（barrierDismissible: false）。
class AnnouncementDialog extends StatelessWidget {
  /// 公告数据
  final Announcement announcement;

  /// 已读回调
  final VoidCallback? onRead;

  /// 构造函数
  const AnnouncementDialog({
    super.key,
    required this.announcement,
    this.onRead,
  });

  /// 显示公告弹窗
  ///
  /// [context] BuildContext
  /// [announcement] 公告数据
  /// [onRead] 用户点击"朕已阅"后的回调（通常用于标记已读）
  static Future<void> show(
    BuildContext context, {
    required Announcement announcement,
    VoidCallback? onRead,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AnnouncementDialog(
        announcement: announcement,
        onRead: onRead,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ann = announcement;

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            Icons.campaign,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ann.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 发布时间
            if (ann.publishedAt.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _formatDate(ann.publishedAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
            // 公告内容（可滚动）
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: SingleChildScrollView(
                child: Text(
                  ann.content,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () {
            onRead?.call();
            Navigator.of(context).pop();
          },
          child: const Text('朕已阅'),
        ),
      ],
    );
  }

  /// 格式化日期显示
  String _formatDate(String isoDate) {
    try {
      final dt = DateTime.parse(isoDate);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return isoDate;
    }
  }
}
