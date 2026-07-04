import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/daily_quote.dart';

void main() {
  group('DailyQuote.fromJson', () {
    test('完整 JSON 正确解析所有字段', () {
      final json = {
        'id': 42,
        'content': '千里之行，始于足下。',
        'source': '老子·道德经',
        'quote_date': '2025-07-04',
      };

      final quote = DailyQuote.fromJson(json);

      expect(quote.content, '千里之行，始于足下。');
      expect(quote.source, '老子·道德经');
      expect(quote.quoteDate, '2025-07-04');
    });

    test('snake_case 字段正确映射到 camelCase 属性', () {
      final json = {
        'id': 1,
        'content': '内容',
        'source': '来源',
        'quote_date': '2025-01-15',
      };

      final quote = DailyQuote.fromJson(json);

      expect(quote.quoteDate, '2025-01-15');
    });

    test('缺少 source 时默认空字符串', () {
      final json = {
        'id': 1,
        'content': '无名格言',
        'quote_date': '2025-07-04',
      };

      final quote = DailyQuote.fromJson(json);

      expect(quote.source, '');
    });

    test('所有字段缺失时使用默认值', () {
      final json = <String, dynamic>{};

      final quote = DailyQuote.fromJson(json);

      expect(quote.content, '');
      expect(quote.source, '');
      expect(quote.quoteDate, '');
    });

    test('toString 包含 source 和 quoteDate', () {
      const quote = DailyQuote(
        content: '',
        source: '测试来源',
        quoteDate: '2025-07-04',
      );

      expect(quote.toString(), contains('测试来源'));
      expect(quote.toString(), contains('2025-07-04'));
    });
  });
}
