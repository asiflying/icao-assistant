import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/network/api_client.dart';
import '../data/models/announcement.dart';

/// 公告状态管理
///
/// 管理公告列表的获取和已读状态。
/// 已读公告 ID 存储在 SharedPreferences 中（JSON 数组格式）。
class AnnouncementNotifier extends AsyncNotifier<List<Announcement>> {
  /// ApiClient 实例
  late final ApiClient _apiClient;

  /// SharedPreferences 实例
  SharedPreferences? _prefs;

  @override
  List<Announcement> build() {
    _apiClient = ref.read(apiClientProvider);
    return [];
  }

  /// 获取公告列表
  ///
  /// 调用 ApiClient.getAnnouncements() 获取有效公告。
  Future<void> fetchAnnouncements() async {
    state = const AsyncLoading();
    try {
      final announcements = await _apiClient.getAnnouncements();
      state = AsyncData(announcements);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  /// 标记公告为已读
  ///
  /// 将公告 ID 添加到 SharedPreferences 的已读列表中。
  Future<void> markAsRead(int id) async {
    _prefs ??= await SharedPreferences.getInstance();
    final readIds = await getReadIds();
    if (!readIds.contains(id)) {
      readIds.add(id);
      final jsonStr = jsonEncode(readIds);
      await _prefs!.setString(AppConstants.keyReadAnnouncementIds, jsonStr);
    }
  }

  /// 获取已读公告 ID 列表
  ///
  /// 从 SharedPreferences 读取已读公告 ID 列表。
  Future<List<int>> getReadIds() async {
    _prefs ??= await SharedPreferences.getInstance();
    final jsonStr = _prefs!.getString(AppConstants.keyReadAnnouncementIds);
    if (jsonStr == null || jsonStr.isEmpty) return [];
    try {
      final list = jsonDecode(jsonStr) as List;
      return list.map((e) => e as int).toList();
    } catch (_) {
      return [];
    }
  }

  /// 获取未读公告列表
  ///
  /// 从当前状态中过滤出未读的公告。
  Future<List<Announcement>> getUnreadAnnouncements() async {
    final announcements = state.valueOrNull ?? [];
    final readIds = await getReadIds();
    return announcements
        .where((a) => !readIds.contains(a.id))
        .toList();
  }
}

/// 公告 Provider
final announcementProvider =
    AsyncNotifierProvider<AnnouncementNotifier, List<Announcement>>(
        AnnouncementNotifier.new);
