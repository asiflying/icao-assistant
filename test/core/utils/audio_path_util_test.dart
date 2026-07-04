import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/utils/audio_path_util.dart';

/// AudioPathUtil 音频路径工具单元测试
void main() {
  group('AudioPathUtil.getAudioPath', () {
    test('should return assets/audio/001.opus for input 1', () {
      expect(AudioPathUtil.getAudioPath(1), 'assets/audio/001.opus');
    });

    test('should return assets/audio/010.opus for input 10', () {
      expect(AudioPathUtil.getAudioPath(10), 'assets/audio/010.opus');
    });

    test('should return assets/audio/100.opus for input 100', () {
      expect(AudioPathUtil.getAudioPath(100), 'assets/audio/100.opus');
    });

    test('should return assets/audio/900.opus for input 900', () {
      expect(AudioPathUtil.getAudioPath(900), 'assets/audio/900.opus');
    });

    test('should correctly pad single digit values', () {
      expect(AudioPathUtil.getAudioPath(5), 'assets/audio/005.opus');
      expect(AudioPathUtil.getAudioPath(9), 'assets/audio/009.opus');
    });

    test('should correctly pad double digit values', () {
      expect(AudioPathUtil.getAudioPath(42), 'assets/audio/042.opus');
      expect(AudioPathUtil.getAudioPath(99), 'assets/audio/099.opus');
    });

    test('should not add extra padding for triple digit values', () {
      expect(AudioPathUtil.getAudioPath(500), 'assets/audio/500.opus');
      expect(AudioPathUtil.getAudioPath(999), 'assets/audio/999.opus');
    });
  });
}
