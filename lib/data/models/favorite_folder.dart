import '../../core/constants/stats_constants.dart';

/// 收藏夹模型
///
/// 与 v2 的「单一收藏集合」相比，v3 用多个收藏夹组织句子：
/// - [sentenceIds] **顺序即用户在夹内的拖拽顺序**，新句追加到末尾；
/// - 失效的 `blueBookOrder`（句子被下架）**保留不删**，
///   由 UI / 导出侧过滤并计数，避免一次误删造成不可恢复的数据丢失；
/// - 句子可同时属于多个收藏夹，因此「星标实心」= 属于 ≥1 个夹。
class FavoriteFolder {
  /// 收藏夹唯一标识：默认夹固定为 `default`，新建为 `f{epochMs}`
  final String id;

  /// 名称（落库前已 trim / 补默认名 / 去重）
  final String name;

  /// 夹内句子的 `blueBookOrder`（有序）
  final List<int> sentenceIds;

  /// 创建时间（用于列表「创建时间升序」展示，同时作为新夹顺序依据）
  final DateTime createdAt;

  const FavoriteFolder({
    required this.id,
    required this.name,
    this.sentenceIds = const <int>[],
    required this.createdAt,
  });

  /// 空名兜底名称（PRD §7.2：落库时替换）
  static const String emptyNameFallback = '未命名收藏夹';

  /// 默认收藏夹 ID
  static const String defaultFolderId = 'default';

  /// 从 JSON 构造
  ///
  /// 容错：字段类型非法时逐项降级，绝不因脏数据抛异常中断启动。
  factory FavoriteFolder.fromJson(Map<String, dynamic> json) {
    final rawIds = json['sentenceIds'];
    final ids = <int>[];
    if (rawIds is List) {
      for (final item in rawIds) {
        if (item is num) ids.add(item.toInt());
      }
    }
    final createdAtRaw = json['createdAt'];
    return FavoriteFolder(
      id: json['id'] is String ? json['id'] as String : defaultFolderId,
      name: sanitize(json['name'] is String ? json['name'] as String : ''),
      sentenceIds: ids,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        createdAtRaw is num ? createdAtRaw.toInt() : 0,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'sentenceIds': sentenceIds,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  FavoriteFolder copyWith({String? name, List<int>? sentenceIds}) {
    return FavoriteFolder(
      id: id,
      name: name ?? this.name,
      sentenceIds: sentenceIds ?? this.sentenceIds,
      createdAt: createdAt,
    );
  }

  /// 名称清洗：去首尾空格 → 空则兜底 → 截断到上限长度
  static String sanitize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return emptyNameFallback;
    if (trimmed.length <= StatsConstants.maxFolderNameLength) return trimmed;
    return trimmed.substring(0, StatsConstants.maxFolderNameLength);
  }

  /// 名称去重：与 [taken] 冲突时追加 `(2)`、`(3)`…
  ///
  /// 追加后缀后仍需满足长度上限，因此先按「上限 - 后缀长度」截断原名，
  /// 避免出现 21 个字符的名称。
  static String unique(String raw, Set<String> taken) {
    final base = sanitize(raw);
    if (!taken.contains(base)) return base;
    for (var index = 2; index < 100; index++) {
      final suffix = '($index)';
      final limit = StatsConstants.maxFolderNameLength - suffix.length;
      final head = base.length > limit ? base.substring(0, limit) : base;
      final candidate = '$head$suffix';
      if (!taken.contains(candidate)) return candidate;
    }
    return base;
  }
}
