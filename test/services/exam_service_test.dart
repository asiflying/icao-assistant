import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:icao_assistant/core/constants/app_constants.dart';
import 'package:icao_assistant/data/models/exam_blessing.dart';
import 'package:icao_assistant/services/exam_service.dart';

void main() {
  group('ExamService.shouldShowEveBlessing', () {
    final examDate = DateTime(2026, 12, 20);

    test('考试日期恰好是明天 → 展示', () {
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 19),
        ),
        isTrue,
      );
    });

    test('今天就是考试日 / 还有两天 / 已过 → 不展示', () {
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 20),
        ),
        isFalse,
      );
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 18),
        ),
        isFalse,
      );
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 21),
        ),
        isFalse,
      );
    });

    test('未设置考试日期 → 不展示', () {
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: null,
          today: DateTime(2026, 12, 19),
        ),
        isFalse,
      );
    });

    test('当天已展示过 → 不再展示', () {
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 19),
          lastShownDate: '2026-12-19',
        ),
        isFalse,
      );
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 19),
          lastShownDate: '2026-12-18',
        ),
        isTrue,
      );
    });

    test('只比较自然日，忽略时分秒', () {
      expect(
        ExamService.shouldShowEveBlessing(
          examDate: examDate,
          today: DateTime(2026, 12, 19, 23, 59, 59),
        ),
        isTrue,
      );
    });
  });

  group('ExamService.pickBlessing', () {
    test('列表为空 → 默认祝福', () {
      expect(
        ExamService.pickBlessing(const [], Random(1)),
        ExamService.fallbackBlessing,
      );
    });

    test('全部为空白内容 → 默认祝福', () {
      const list = [
        ExamBlessing(id: 1, content: '   '),
        ExamBlessing(id: 2, content: ''),
      ];
      expect(
        ExamService.pickBlessing(list, Random(1)),
        ExamService.fallbackBlessing,
      );
    });

    test('从有效列表中抽取并去除首尾空白', () {
      const list = [
        ExamBlessing(id: 1, content: '  祝考试顺利！ '),
        ExamBlessing(id: 2, content: '   '),
      ];
      expect(ExamService.pickBlessing(list, Random(7)), '祝考试顺利！');
    });
  });

  group('ExamService.shouldReportExam', () {
    test('当日首次上报 / 未设置考试日期 / 当日改期 / 已上报', () {
      expect(
        ExamService.shouldReportExam(
          examDate: '2026-12-20',
          today: '2026-12-15',
        ),
        isTrue,
      );
      expect(
        ExamService.shouldReportExam(
          examDate: null,
          today: '2026-12-15',
        ),
        isFalse,
      );
      expect(
        ExamService.shouldReportExam(
          examDate: '2026-12-21',
          today: '2026-12-15',
          lastReportDate: '2026-12-15',
          lastReportExamDate: '2026-12-20',
        ),
        isTrue,
      );
      expect(
        ExamService.shouldReportExam(
          examDate: '2026-12-20',
          today: '2026-12-15',
          lastReportDate: '2026-12-15',
          lastReportExamDate: '2026-12-20',
        ),
        isFalse,
      );
      expect(
        ExamService.shouldReportExam(
          examDate: '2026-12-20',
          today: '2026-12-16',
          lastReportDate: '2026-12-15',
          lastReportExamDate: '2026-12-20',
        ),
        isTrue,
      );
    });
  });

  group('ExamService.ensureDeviceId', () {
    test('首次生成并持久化，之后复用同一匿名标识', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final first = await ExamService.ensureDeviceId(prefs);
      expect(first.startsWith('dev_'), isTrue);
      expect(first.length, 36);
      expect(RegExp(r'^[0-9A-Za-z_-]+$').hasMatch(first), isTrue);
      expect(prefs.getString(AppConstants.keyDeviceId), first);

      final second = await ExamService.ensureDeviceId(prefs);
      expect(second, first);
    });
  });

  group('ExamBlessing', () {
    test('fromJson 解析并兼容缺失字段', () {
      final blessing =
          ExamBlessing.fromJson({'id': 3, 'content': '祝考试顺利'});
      expect(blessing.id, 3);
      expect(blessing.content, '祝考试顺利');

      final empty = ExamBlessing.fromJson({});
      expect(empty.id, 0);
      expect(empty.content, '');
    });
  });
}
