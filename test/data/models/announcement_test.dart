import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/announcement.dart';

void main() {
  group('Announcement.fromJson', () {
    test('完整 JSON 正确解析所有字段', () {
      final json = {
        'id': 1,
        'title': '欢迎使用阿思ICAO助手',
        'content': 'v3版本上线，新增一言、更新检查等功能。',
        'published_at': '2025-07-04T10:00:00',
      };

      final ann = Announcement.fromJson(json);

      expect(ann.id, 1);
      expect(ann.title, '欢迎使用阿思ICAO助手');
      expect(ann.content, 'v3版本上线，新增一言、更新检查等功能。');
      expect(ann.publishedAt, '2025-07-04T10:00:00');
    });

    test('snake_case 字段正确映射到 camelCase 属性', () {
      final json = {
        'id': 42,
        'title': '标题',
        'content': '内容',
        'published_at': '2025-07-04T10:00:00+08:00',
      };

      final ann = Announcement.fromJson(json);

      expect(ann.publishedAt, '2025-07-04T10:00:00+08:00');
    });

    test('缺少 id 时默认 0', () {
      final json = {
        'title': '标题',
        'content': '内容',
        'published_at': '2025-07-04',
      };

      final ann = Announcement.fromJson(json);

      expect(ann.id, 0);
    });

    test('所有字段缺失时使用默认值', () {
      final json = <String, dynamic>{};

      final ann = Announcement.fromJson(json);

      expect(ann.id, 0);
      expect(ann.title, '');
      expect(ann.content, '');
      expect(ann.publishedAt, '');
      expect(ann.isActive, 1); // 默认值
    });

    test('toString 包含 id 和 title', () {
      const ann = Announcement(
        id: 7,
        title: '测试公告',
        content: '',
        publishedAt: '',
      );

      expect(ann.toString(), contains('7'));
      expect(ann.toString(), contains('测试公告'));
    });
  });

  group('Announcement.fromJson is_active', () {
    test('包含 is_active=1 时正确解析', () {
      final json = {
        'id': 1,
        'title': '活跃公告',
        'content': '内容',
        'published_at': '2025-07-04T10:00:00',
        'is_active': 1,
      };

      final ann = Announcement.fromJson(json);

      expect(ann.isActive, 1);
    });

    test('包含 is_active=0 时正确解析', () {
      final json = {
        'id': 2,
        'title': '已下线公告',
        'content': '内容',
        'published_at': '2025-07-04T10:00:00',
        'is_active': 0,
      };

      final ann = Announcement.fromJson(json);

      expect(ann.isActive, 0);
    });

    test('缺失 is_active 时默认为 1', () {
      final json = {
        'id': 3,
        'title': '普通公告',
        'content': '内容',
        'published_at': '2025-07-04T10:00:00',
      };

      final ann = Announcement.fromJson(json);

      expect(ann.isActive, 1);
    });

    test('is_active 为 null 时默认为 1', () {
      final json = {
        'id': 4,
        'title': '公告',
        'content': '内容',
        'published_at': '2025-07-04T10:00:00',
        'is_active': null,
      };

      final ann = Announcement.fromJson(json);

      expect(ann.isActive, 1);
    });
  });

  group('Announcement.isActive 默认值', () {
    test('构造函数默认 isActive 为 1', () {
      const ann = Announcement(
        id: 1,
        title: '标题',
        content: '内容',
        publishedAt: '2025-07-04',
      );

      expect(ann.isActive, 1);
    });

    test('构造函数可指定 isActive 为 0', () {
      const ann = Announcement(
        id: 1,
        title: '标题',
        content: '内容',
        publishedAt: '2025-07-04',
        isActive: 0,
      );

      expect(ann.isActive, 0);
    });
  });

  group('Announcement.toString 包含 isActive', () {
    test('toString 输出包含 isActive 字段', () {
      const ann = Announcement(
        id: 5,
        title: '测试',
        content: '',
        publishedAt: '',
        isActive: 0,
      );

      expect(ann.toString(), contains('isActive'));
      expect(ann.toString(), contains('0'));
    });
  });
}
