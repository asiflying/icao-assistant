/// 公告数据模型
///
/// 对应服务端 `/api/announcements` 和 `/api/announcements/history` 接口返回的数组元素。
class Announcement {
  /// 公告 ID
  final int id;

  /// 公告标题
  final String title;

  /// 公告内容
  final String content;

  /// 发布时间（ISO 8601 格式，如 "2025-07-04T10:00:00"）
  final String publishedAt;

  /// 是否对外可见（1=已发布, 0=已下线，默认1）
  ///
  /// 仅历史公告接口返回此字段，普通公告接口不返回时默认为1。
  final int isActive;

  const Announcement({
    required this.id,
    required this.title,
    required this.content,
    required this.publishedAt,
    this.isActive = 1,
  });

  /// 从 JSON Map 构造 Announcement
  ///
  /// 服务端返回的字段为 snake_case，此处转换为 Dart camelCase。
  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      publishedAt: json['published_at'] as String? ?? '',
      isActive: json['is_active'] as int? ?? 1,
    );
  }

  /// 复制并修改部分字段
  Announcement copyWith({
    int? id,
    String? title,
    String? content,
    String? publishedAt,
    int? isActive,
  }) {
    return Announcement(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      publishedAt: publishedAt ?? this.publishedAt,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  String toString() {
    return 'Announcement(id: $id, title: $title, isActive: $isActive)';
  }
}
