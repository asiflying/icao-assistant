import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../data/models/announcement.dart';
import '../../widgets/shared/responsive_layout.dart';

/// 历史公告页面
///
/// 展示所有公告（含已下线），按发布时间降序排列。
/// 每条公告以 Card 形式展示标题、发布时间、内容和状态标签。
class AnnouncementHistoryPage extends ConsumerStatefulWidget {
  const AnnouncementHistoryPage({super.key});

  @override
  ConsumerState<AnnouncementHistoryPage> createState() =>
      _AnnouncementHistoryPageState();
}

class _AnnouncementHistoryPageState
    extends ConsumerState<AnnouncementHistoryPage> {
  /// 公告列表
  List<Announcement>? _announcements;

  /// 错误信息（加载失败时设置）
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  /// 加载历史公告数据
  Future<void> _loadHistory() async {
    setState(() {
      _errorMessage = null;
    });

    try {
      final apiClient = ref.read(apiClientProvider);
      final result = await apiClient.getAnnouncementHistory();

      if (mounted) {
        setState(() {
          _announcements = result;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = '加载失败：$e';
        });
      }
    }
  }

  /// 格式化日期显示
  String _formatDate(String dateStr) {
    if (dateStr.isEmpty) return '未知';
    try {
      final dt = DateTime.parse(dateStr);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:'
          '${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateStr;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('历史公告'),
      ),
      body: _buildBody(),
    );
  }

  /// 构建列表主体
  Widget _buildBody() {
    // 加载中
    if (_announcements == null && _errorMessage == null) {
      return const Center(child: CircularProgressIndicator());
    }

    // 加载失败
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 16),
              Text(_errorMessage!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadHistory,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }

    // 空列表
    if (_announcements!.isEmpty) {
      return const Center(
        child: Text('暂无公告'),
      );
    }

    // 公告列表
    return RefreshIndicator(
      onRefresh: _loadHistory,
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免卡片铺满超宽屏
      child: MaxWidthContent(
        horizontalPadding: 0,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _announcements!.length,
          itemBuilder: (context, index) {
            final announcement = _announcements![index];
            return _buildAnnouncementCard(announcement);
          },
        ),
      ),
    );
  }

  /// 构建单条公告卡片
  Widget _buildAnnouncementCard(Announcement announcement) {
    final isActive = announcement.isActive == 1;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题行
            Row(
              children: [
                Expanded(
                  child: Text(
                    announcement.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // 状态标签
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.green.withValues(alpha: 0.1)
                        : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isActive ? '已发布' : '已下线',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? Colors.green : Colors.grey,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 发布时间
            Text(
              _formatDate(announcement.publishedAt),
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 12),
            // 内容
            Text(
              announcement.content,
              style: const TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
