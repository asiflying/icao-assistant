/// 每日一言数据模型
///
/// 对应服务端 `/api/quote` 接口返回的 data 字段。
class DailyQuote {
  /// 名言内容
  final String content;

  /// 来源/出处
  final String source;

  /// 日期（yyyy-MM-dd 格式）
  final String quoteDate;

  const DailyQuote({
    required this.content,
    required this.source,
    required this.quoteDate,
  });

  /// 从 JSON Map 构造 DailyQuote
  ///
  /// 服务端返回的字段为 snake_case，此处转换为 Dart camelCase。
  factory DailyQuote.fromJson(Map<String, dynamic> json) {
    return DailyQuote(
      content: json['content'] as String? ?? '',
      source: json['source'] as String? ?? '',
      quoteDate: json['quote_date'] as String? ?? '',
    );
  }

  @override
  String toString() {
    return 'DailyQuote(source: $source, date: $quoteDate)';
  }
}
