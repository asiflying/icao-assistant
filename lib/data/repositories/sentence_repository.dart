import 'dart:convert';

import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import '../models/sentence_model.dart';

/// 句子数据仓库
///
/// 负责从 assets JSON 文件加载并解析句子数据。
/// 采用 Repository 模式，UI 层不直接接触数据源。
class SentenceRepository {
  /// 加载全部句子数据
  ///
  /// 从 [AppConstants.sentencesJsonPath] 读取 JSON 文件，
  /// 解析为 [Sentence] 对象列表。
  ///
  /// 返回 721 条有效句子数据。
  Future<List<Sentence>> loadSentences() async {
    final jsonStr = await rootBundle.loadString(AppConstants.sentencesJsonPath);
    return _parseJson(jsonStr);
  }

  /// 解析 JSON 字符串为句子列表
  List<Sentence> _parseJson(String jsonStr) {
    final List<dynamic> jsonList = json.decode(jsonStr) as List<dynamic>;
    return jsonList
        .map((item) => Sentence.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
