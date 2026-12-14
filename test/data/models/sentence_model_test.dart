import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';

/// Sentence 数据模型单元测试
void main() {
  group('Sentence', () {
    test('fromJson should correctly parse all fields from JSON', () {
      final json = <String, dynamic>{
        'blueBookOrder': 1,
        'levelOrder': 14,
        'level': 2,
        'englishText': 'Maintaining FL310.',
        'chineseText': '保持高度层 310',
      };

      final sentence = Sentence.fromJson(json);

      expect(sentence.blueBookOrder, 1);
      expect(sentence.levelOrder, 14);
      expect(sentence.level, 2);
      expect(sentence.englishText, 'Maintaining FL310.');
      expect(sentence.chineseText, '保持高度层 310');
    });

    test('fromJson should parse last entry fields correctly', () {
      final json = <String, dynamic>{
        'blueBookOrder': 900,
        'levelOrder': 392,
        'level': 3,
        'englishText': 'We had to go around due to unstable approach.',
        'chineseText': '我们必须复飞是因为进近不稳定',
      };

      final sentence = Sentence.fromJson(json);

      expect(sentence.blueBookOrder, 900);
      expect(sentence.levelOrder, 392);
      expect(sentence.level, 3);
      expect(sentence.englishText, 'We had to go around due to unstable approach.');
      expect(sentence.chineseText, '我们必须复飞是因为进近不稳定');
    });

    test('audioAssetPath should generate zero-padded path for single digit', () {
      final sentence = _createSentence(blueBookOrder: 1);
      expect(sentence.audioAssetPath, 'assets/audio/001.opus');
    });

    test('audioAssetPath should generate zero-padded path for double digit', () {
      final sentence = _createSentence(blueBookOrder: 10);
      expect(sentence.audioAssetPath, 'assets/audio/010.opus');
    });

    test('audioAssetPath should generate correct path for triple digit', () {
      final sentence = _createSentence(blueBookOrder: 100);
      expect(sentence.audioAssetPath, 'assets/audio/100.opus');
    });

    test('audioAssetPath should generate correct path for max value 900', () {
      final sentence = _createSentence(blueBookOrder: 900);
      expect(sentence.audioAssetPath, 'assets/audio/900.opus');
    });

    test('levelLabel should return "等级2" for level 2', () {
      final sentence = _createSentence(level: 2);
      expect(sentence.levelLabel, '等级2');
    });

    test('levelLabel should return "等级3" for level 3', () {
      final sentence = _createSentence(level: 3);
      expect(sentence.levelLabel, '等级3');
    });

    test('levelLabel should return "等级4" for level 4', () {
      final sentence = _createSentence(level: 4);
      expect(sentence.levelLabel, '等级4');
    });
  });

  group('SortMode', () {
    test('blueBook label should return "小蓝本顺序"', () {
      expect(SortMode.blueBook.label, '小蓝本顺序');
    });

    test('level label should return "按等级排序"', () {
      expect(SortMode.level.label, '按等级排序');
    });

    test('fromString should return correct mode for valid strings', () {
      expect(SortMode.fromString('blueBook'), SortMode.blueBook);
      expect(SortMode.fromString('level'), SortMode.level);
    });

    test('fromString should default to blueBook for null or invalid', () {
      expect(SortMode.fromString(null), SortMode.blueBook);
      expect(SortMode.fromString('invalid'), SortMode.blueBook);
    });
  });

  group('PlayMode', () {
    test('autoNext label should return "自动播放下一句"', () {
      expect(PlayMode.autoNext.label, '自动播放下一句');
    });

    test('loopCurrent label should return "连续循环播放"', () {
      expect(PlayMode.loopCurrent.label, '连续循环播放');
    });

    test('pauseAfter label should return "播放完暂停"', () {
      expect(PlayMode.pauseAfter.label, '播放完暂停');
    });

    test('fromString should return correct mode for valid strings', () {
      expect(PlayMode.fromString('autoNext'), PlayMode.autoNext);
      expect(PlayMode.fromString('loopCurrent'), PlayMode.loopCurrent);
      expect(PlayMode.fromString('pauseAfter'), PlayMode.pauseAfter);
    });

    test('fromString should default to autoNext for null or invalid', () {
      expect(PlayMode.fromString(null), PlayMode.autoNext);
      expect(PlayMode.fromString('invalid'), PlayMode.autoNext);
    });
  });

  group('ThemeModePreference', () {
    test('system toThemeMode should return ThemeMode.system', () {
      expect(ThemeModePreference.system.toThemeMode(), ThemeMode.system);
    });

    test('light toThemeMode should return ThemeMode.light', () {
      expect(ThemeModePreference.light.toThemeMode(), ThemeMode.light);
    });

    test('dark toThemeMode should return ThemeMode.dark', () {
      expect(ThemeModePreference.dark.toThemeMode(), ThemeMode.dark);
    });

    test('system label should return "跟随系统"', () {
      expect(ThemeModePreference.system.label, '跟随系统');
    });

    test('light label should return "浅色模式"', () {
      expect(ThemeModePreference.light.label, '浅色模式');
    });

    test('dark label should return "深色模式"', () {
      expect(ThemeModePreference.dark.label, '深色模式');
    });

    test('fromString should return correct mode for valid strings', () {
      expect(ThemeModePreference.fromString('system'), ThemeModePreference.system);
      expect(ThemeModePreference.fromString('light'), ThemeModePreference.light);
      expect(ThemeModePreference.fromString('dark'), ThemeModePreference.dark);
    });

    test('fromString should default to system for null or invalid', () {
      expect(ThemeModePreference.fromString(null), ThemeModePreference.system);
      expect(ThemeModePreference.fromString('invalid'), ThemeModePreference.system);
    });
  });

  group('PlaylistSource', () {
    test('folder 与旧值 favorites 都解析为 folder（深链兼容）', () {
      expect(PlaylistSource.fromString('folder'), PlaylistSource.folder);
      // v2 分享链接里是 source=favorites，v3 必须仍然落到收藏夹来源，
      // 否则旧链接会退回「全部句子」并把 index 指向错误列表。
      expect(PlaylistSource.fromString('favorites'), PlaylistSource.folder);
    });

    test('缺省与非法值回落 all', () {
      expect(PlaylistSource.fromString(null), PlaylistSource.all);
      expect(PlaylistSource.fromString(''), PlaylistSource.all);
      expect(PlaylistSource.fromString('invalid'), PlaylistSource.all);
    });
  });
}

/// 创建测试用 Sentence 对象的辅助方法
Sentence _createSentence({
  int blueBookOrder = 1,
  int levelOrder = 1,
  int level = 2,
  String englishText = 'test',
  String chineseText = '测试',
}) {
  return Sentence(
    blueBookOrder: blueBookOrder,
    levelOrder: levelOrder,
    level: level,
    englishText: englishText,
    chineseText: chineseText,
  );
}
