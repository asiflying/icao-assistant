import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/repositories/sentence_repository.dart';

/// SentenceRepository 数据仓库测试
///
/// 依赖 TestWidgetsFlutterBinding 来初始化 rootBundle，
/// 以便在测试环境中加载 assets/data/sentences.json。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SentenceRepository repository;

  setUp(() {
    repository = SentenceRepository();
  });

  test('loadSentences should return exactly 721 sentences', () async {
    final sentences = await repository.loadSentences();
    expect(sentences.length, 721);
  });

  test('first sentence should have correct field values', () async {
    final sentences = await repository.loadSentences();
    final first = sentences.first;

    expect(first.blueBookOrder, 1);
    expect(first.levelOrder, 14);
    expect(first.level, 2);
    expect(first.englishText, 'Maintaining FL310.');
    expect(first.chineseText, '保持高度层 310');
  });

  test('last sentence should have correct field values', () async {
    final sentences = await repository.loadSentences();
    final last = sentences.last;

    expect(last.blueBookOrder, 900);
    expect(last.levelOrder, 392);
    expect(last.level, 3);
    expect(last.englishText, 'We had to go around due to unstable approach.');
    expect(last.chineseText, '我们必须复飞是因为进近不稳定');
  });

  test('no englishText should end with newline character', () async {
    final sentences = await repository.loadSentences();

    for (final sentence in sentences) {
      expect(
        sentence.englishText.endsWith('\n'),
        isFalse,
        reason:
            'Sentence blueBookOrder=${sentence.blueBookOrder} englishText '
            'ends with \\n: "${sentence.englishText}"',
      );
    }
  });
}
