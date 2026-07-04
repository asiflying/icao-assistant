import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/utils/audio_path_util.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/data/repositories/sentence_repository.dart';

/// 数据完整性验证测试
///
/// 验证 sentences.json 的数据完整性以及音频文件的完备性。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Sentence> sentences;

  setUpAll(() async {
    final repository = SentenceRepository();
    sentences = await repository.loadSentences();
  });

  group('数据字段完整性', () {
    test('每条数据应包含完整的5个字段（blueBookOrder, levelOrder, level, englishText, chineseText）', () {
      for (final s in sentences) {
        expect(s.blueBookOrder, greaterThan(0),
            reason: 'blueBookOrder 应大于 0');
        expect(s.levelOrder, greaterThan(0),
            reason: 'levelOrder 应大于 0');
        expect(s.englishText, isNotEmpty,
            reason: 'englishText 不应为空 (blueBookOrder=${s.blueBookOrder})');
        expect(s.chineseText, isNotEmpty,
            reason: 'chineseText 不应为空 (blueBookOrder=${s.blueBookOrder})');
      }
    });
  });

  group('等级字段验证', () {
    test('level 字段值只可能是 2、3、4', () {
      final validLevels = {2, 3, 4};
      for (final s in sentences) {
        expect(
          validLevels.contains(s.level),
          isTrue,
          reason: 'blueBookOrder=${s.blueBookOrder} 的 level=${s.level} 不在 [2,3,4] 范围内',
        );
      }
    });
  });

  group('levelOrder 连续性验证', () {
    test('levelOrder 应从 1 到 721 连续不重复', () {
      expect(sentences.length, 721);

      final levelOrders = sentences.map((s) => s.levelOrder).toList()..sort();

      // 验证唯一性
      final uniqueOrders = levelOrders.toSet();
      expect(uniqueOrders.length, 721,
          reason: 'levelOrder 存在重复值');

      // 验证连续性：1 到 721
      for (int i = 0; i < 721; i++) {
        expect(
          levelOrders[i],
          i + 1,
          reason: 'levelOrder 在位置 $i 应为 ${i + 1}，但实际为 ${levelOrders[i]}',
        );
      }
    });
  });

  group('音频文件完备性', () {
    test('每个 blueBookOrder 对应的音频文件应在 assets/audio/ 中存在', () {
      for (final s in sentences) {
        final audioPath = AudioPathUtil.getAudioPath(s.blueBookOrder);
        // rootBundle 路径以 "assets/" 开头，实际文件路径相同
        final file = File(audioPath);

        expect(
          file.existsSync(),
          isTrue,
          reason: '音频文件不存在: $audioPath (blueBookOrder=${s.blueBookOrder})',
        );
      }
    });
  });
}
