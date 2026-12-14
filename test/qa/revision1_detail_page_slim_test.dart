import 'package:flutter_test/flutter_test.dart';

import 'support/repo_files.dart';

/// 修订 1「播放详情页精简」的源码级验收（QA 独立验证）
///
/// 这几条是**删除型**需求：功能被拿掉后没有任何可运行的入口可供测试，
/// 只能对源码做断言，否则下次重构极易被"顺手加回来"而无人发现。
void main() {
  group('修订1 · 播放详情页精简', () {
    test('详情页不再出现收听次数（playCount / FormatUtil.playCount）', () {
      final source = RepoFiles.read('lib/features/audio_detail/audio_detail_page.dart');
      expect(
        source.contains('playCount'),
        isFalse,
        reason: '详情页 AppBar 标题应只有「第 N 句」，不应再拼收听次数',
      );
      expect(source.contains('FormatUtil'), isFalse);
    });

    test('播放控制条不再出现时钟同步提示 / clockOffsetReadyNotifier / audio_handler', () {
      final source =
          RepoFiles.read('lib/features/audio_detail/widgets/playback_controls.dart');
      expect(source.contains('系统时钟已同步'), isFalse);
      expect(source.contains('clockOffsetReadyNotifier'), isFalse);
      expect(
        source.contains('audio_handler.dart'),
        isFalse,
        reason: 'UI 层不应再耦合媒体会话实现细节',
      );
    });

    test('收听次数仍保留在「听音频」列表项上（用户要求只在这里显示）', () {
      final source =
          RepoFiles.read('lib/features/audio_list/widgets/sentence_list_tile.dart');
      expect(source.contains('sentencePlayCountProvider'), isTrue);
      expect(source.contains('FormatUtil.playCount'), isTrue);
    });

    test('生产代码（lib/）已无「系统时钟已同步」「灵动岛可平滑」文案', () {
      // 只扫 lib/：test/ 里的断言为了表达"不得出现"必然含有该字面量，
      // 把它们算进命中会让这条断言自我否定。发布产物只包含 lib/。
      final files = RepoFiles.libDartFiles();
      expect(files.length, greaterThan(50), reason: '扫描范围异常，断言语义失效');
      for (final relative in files) {
        final content = RepoFiles.read(relative);
        expect(
          content.contains('系统时钟已同步'),
          isFalse,
          reason: '$relative 仍残留「系统时钟已同步」',
        );
        expect(
          content.contains('灵动岛可平滑'),
          isFalse,
          reason: '$relative 仍残留「灵动岛可平滑」',
        );
      }
    });

    test('audio_detail 目录整体不再依赖媒体会话实现（audio_handler）', () {
      final files = RepoFiles.libDartFiles(subDir: 'lib/features/audio_detail');
      expect(files, isNotEmpty, reason: '目录路径失效会让本断言变成空转');
      for (final path in files) {
        expect(
          RepoFiles.read(path).contains('services/audio_handler.dart'),
          isFalse,
          reason: '$path 仍 import 了 audio_handler.dart',
        );
      }
    });
  });
}
