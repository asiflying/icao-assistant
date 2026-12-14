/// 句子数据模型与相关枚举定义
///
/// 包含：
/// - [Sentence] 句子数据模型
/// - [SortMode] 排序模式枚举
/// - [PlayMode] 播放模式枚举
/// - [ThemeModePreference] 主题模式偏好枚举
library;

import 'package:flutter/material.dart';

import '../../core/utils/audio_path_util.dart';

/// 排序模式枚举
enum SortMode {
  /// 小蓝本顺序（按 blueBookOrder 升序）
  blueBook,

  /// 按等级排序（按 levelOrder 升序）
  level;

  /// 中文标签
  String get label {
    switch (this) {
      case SortMode.blueBook:
        return '小蓝本顺序';
      case SortMode.level:
        return '按等级排序';
    }
  }

  /// 从字符串解析排序模式
  static SortMode fromString(String? value) {
    return SortMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SortMode.blueBook,
    );
  }
}

/// 播放模式枚举
enum PlayMode {
  /// 自动播放下一句
  autoNext,

  /// 连续循环播放当前句
  loopCurrent,

  /// 播放完后暂停
  pauseAfter,

  /// 播放完暂停 N 秒后自动播放下一句
  pauseThenNext;

  /// 中文标签
  String get label {
    switch (this) {
      case PlayMode.autoNext:
        return '自动播放下一句';
      case PlayMode.loopCurrent:
        return '连续循环播放';
      case PlayMode.pauseAfter:
        return '播放完暂停';
      case PlayMode.pauseThenNext:
        return '播放完暂停后自动下一句';
    }
  }

  /// 从字符串解析播放模式
  static PlayMode fromString(String? value) {
    return PlayMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => PlayMode.autoNext,
    );
  }
}

/// 播放列表来源枚举
///
/// 播放器的 `currentIndex` 始终表示「在当前播放列表中的位置」，
/// 而全量列表与某个收藏夹列表的长度和顺序都不同，因此必须显式记录
/// 索引所属的列表（收藏夹还需记录是「哪一个夹」），否则上一句 / 下一句
/// 会播放到错误的句子。
///
/// v3.0.1 把 v2 的 `favorites` 单例改为 `folder` + `currentFolderId`：
/// 一句可同时属于多个收藏夹，仅凭 `favorites` 无法确定播放列表。
enum PlaylistSource {
  /// 全量句子列表（「听音频」一级界面，取 sentenceListProvider.sortedSentences）
  all,

  /// 某个收藏夹内的有序句式（取 folderSentencesProvider(folderId)）
  folder;

  /// 中文标签（用于日志与调试）
  String get label {
    switch (this) {
      case PlaylistSource.all:
        return '全部句子';
      case PlaylistSource.folder:
        return '收藏夹';
    }
  }

  /// 从字符串解析播放列表来源
  ///
  /// 兼容旧深链：v2 的 `source=favorites` 仍映射到 [PlaylistSource.folder]，
  /// 由 `folder` 查询参数（缺省回落默认夹）决定具体列表。
  static PlaylistSource fromString(String? value) {
    if (value == 'favorites' || value == 'folder') return PlaylistSource.folder;
    return PlaylistSource.all;
  }
}

/// 主题模式偏好枚举
enum ThemeModePreference {
  /// 跟随系统
  system,

  /// 浅色模式
  light,

  /// 深色模式
  dark;

  /// 中文标签
  String get label {
    switch (this) {
      case ThemeModePreference.system:
        return '跟随系统';
      case ThemeModePreference.light:
        return '浅色模式';
      case ThemeModePreference.dark:
        return '深色模式';
    }
  }

  /// 转换为 Flutter ThemeMode
  ThemeMode toThemeMode() {
    switch (this) {
      case ThemeModePreference.system:
        return ThemeMode.system;
      case ThemeModePreference.light:
        return ThemeMode.light;
      case ThemeModePreference.dark:
        return ThemeMode.dark;
    }
  }

  /// 从字符串解析主题模式偏好
  static ThemeModePreference fromString(String? value) {
    return ThemeModePreference.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ThemeModePreference.system,
    );
  }
}

/// 句子数据模型
///
/// 对应 Excel 表中的一行有效数据。
class Sentence {
  /// 小蓝本顺序（Excel A列，1~900）
  final int blueBookOrder;

  /// 等级顺序（Excel B列，1~721）
  final int levelOrder;

  /// 等级（Excel C列，2/3/4）
  final int level;

  /// 英文原文（Excel D列，已去除末尾 \n）
  final String englishText;

  /// 中文释义（Excel E列）
  final String chineseText;

  const Sentence({
    required this.blueBookOrder,
    required this.levelOrder,
    required this.level,
    required this.englishText,
    required this.chineseText,
  });

  /// 音频资源路径（计算属性）
  ///
  /// 格式：assets/audio/{blueBookOrder 补零至3位}.opus
  String get audioAssetPath => AudioPathUtil.getAudioPath(blueBookOrder);

  /// 等级标签（如 "等级2"）
  String get levelLabel => '等级$level';

  /// 从 JSON Map 构造 Sentence
  factory Sentence.fromJson(Map<String, dynamic> json) {
    return Sentence(
      blueBookOrder: json['blueBookOrder'] as int,
      levelOrder: json['levelOrder'] as int,
      level: json['level'] as int,
      englishText: json['englishText'] as String,
      chineseText: json['chineseText'] as String,
    );
  }

  @override
  String toString() {
    return 'Sentence(blueBookOrder: $blueBookOrder, level: $level, english: $englishText)';
  }
}
