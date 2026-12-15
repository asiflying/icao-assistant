/// 考试祝福语数据模型
///
/// 对应服务端 `GET /api/exam/blessings` 返回的数组元素。
class ExamBlessing {
  /// 祝福语 ID
  final int id;

  /// 祝福语内容
  final String content;

  const ExamBlessing({required this.id, required this.content});

  /// 从 JSON Map 构造 ExamBlessing
  factory ExamBlessing.fromJson(Map<String, dynamic> json) {
    return ExamBlessing(
      id: json['id'] as int? ?? 0,
      content: json['content'] as String? ?? '',
    );
  }

  @override
  String toString() => 'ExamBlessing(id: $id, content: $content)';
}
