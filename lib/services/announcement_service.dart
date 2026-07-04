import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/models/announcement.dart';

/// 公告服务
///
/// 提供公告已读状态管理功能。
/// 已读公告 ID 列表存储在 SharedPreferences 中（JSON 数组格式）。
class AnnouncementService {
  /// 获取已读公告 ID 列表
  ///
  /// 从 SharedPreferences 读取已读公告 ID 列表。
  /// 存储格式为 JSON 数组字符串，如 "[1,3,5]"。
  static Future<List<int>> getReadIds() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(AppConstants.keyReadAnnouncementIds);
    if (jsonStr == null || jsonStr.isEmpty) return [];
    try {
      final list = jsonDecode(jsonStr) as List;
      return list.map((e) => e as int).toList();
    } catch (_) {
      return [];
    }
  }

  /// 标记公告为已读
  ///
  /// 将公告 ID 添加到已读列表中并持久化。
  static Future<void> markAsRead(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final readIds = await getReadIds();
    if (!readIds.contains(id)) {
      readIds.add(id);
      final jsonStr = jsonEncode(readIds);
      await prefs.setString(AppConstants.keyReadAnnouncementIds, jsonStr);
    }
  }

  /// 过滤未读公告
  ///
  /// 从给定公告列表中过滤出未读的公告。
  static Future<List<Announcement>> getUnreadAnnouncements(
    List<Announcement> announcements,
  ) async {
    final readIds = await getReadIds();
    return announcements.where((a) => !readIds.contains(a.id)).toList();
  }
}
