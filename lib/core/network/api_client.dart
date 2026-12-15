import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../data/models/announcement.dart';
import '../../data/models/daily_quote.dart';
import '../../data/models/exam_blessing.dart';
import '../../data/models/update_info.dart';
import '../../services/multi_part_downloader.dart';

/// HTTP API 客户端封装
///
/// 基于 Dio 封装所有与服务端的 HTTP 通信，包括：
/// - 获取最新版本信息（检查更新）
/// - 获取有效公告列表
/// - 获取所有公告（含已下线，历史公告）
/// - 获取今日一言
/// - 提交用户反馈
/// - 下载 APK 文件（带进度回调）
///
/// 统一处理 API 响应格式 `{ code, data, message }`，
/// code=0 表示成功，code=1 表示失败。
class ApiClient {
  /// Dio 实例
  final Dio _dio;

  /// 上次 API 请求是否成功（true=HTTP请求成功，false=网络异常）
  ///
  /// 在 getVersion() 和 getAnnouncements() 中更新，
  /// 供 UpdateService 判断是否保存检查日期。
  bool _lastRequestSucceeded = true;

  /// 构造函数
  ApiClient()
      : _dio = Dio(
          BaseOptions(
            baseUrl: AppConstants.apiBaseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 30),
            headers: {
              'Content-Type': 'application/json',
            },
          ),
        );

  /// 上次请求是否成功（只读属性）
  bool get lastRequestSucceeded => _lastRequestSucceeded;

  /// 获取最新版本信息（检查更新）
  ///
  /// Returns:
  /// - [UpdateInfo] 如果有新版本
  /// - null 如果无更新数据或请求失败
  Future<UpdateInfo?> getVersion() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/version');
      _lastRequestSucceeded = true;
      final code = response.data?['code'] as int? ?? 1;
      if (code != 0) return null;
      final data = response.data?['data'];
      if (data == null || data is! Map<String, dynamic>) return null;
      return UpdateInfo.fromJson(data);
    } catch (e) {
      _lastRequestSucceeded = false;
      return null;
    }
  }

  /// 获取有效公告列表
  ///
  /// Returns:
  /// - 公告列表（可能为空列表）
  Future<List<Announcement>> getAnnouncements() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/announcements');
      _lastRequestSucceeded = true;
      final code = response.data?['code'] as int? ?? 1;
      if (code != 0) return [];
      final data = response.data?['data'];
      if (data == null || data is! List) return [];
      return (data as List)
          .map((e) => Announcement.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _lastRequestSucceeded = false;
      return [];
    }
  }

  /// 获取所有公告（含已下线），按发布时间降序
  ///
  /// 用于客户端"历史公告"页面展示。
  ///
  /// Returns:
  /// - 公告列表（可能为空列表）
  Future<List<Announcement>> getAnnouncementHistory() async {
    try {
      final response =
          await _dio.get<Map<String, dynamic>>('/announcements/history');
      final code = response.data?['code'] as int? ?? 1;
      if (code != 0) return [];
      final data = response.data?['data'];
      if (data == null || data is! List) return [];
      return (data as List)
          .map((e) => Announcement.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// 提交意见反馈
  ///
  /// [email] 用户邮箱
  /// [content] 反馈内容
  ///
  /// Returns: true 成功, false 失败
  Future<bool> submitFeedback(String email, String content) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/feedback',
        data: {
          'email': email,
          'content': content,
        },
      );
      final code = response.data?['code'] as int? ?? 1;
      return code == 0;
    } catch (e) {
      return false;
    }
  }

  /// 获取今日一言
  ///
  /// Returns:
  /// - [DailyQuote] 如果有今日一言
  /// - null 如果无数据或请求失败
  Future<DailyQuote?> getQuote() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/quote');
      final code = response.data?['code'] as int? ?? 1;
      if (code != 0) return null;
      final data = response.data?['data'];
      if (data == null || data is! Map<String, dynamic>) return null;
      return DailyQuote.fromJson(data);
    } catch (e) {
      return null;
    }
  }

  /// 获取生效的考试祝福语列表（前台自定义，离线/失败返回空列表由调用方兜底）
  Future<List<ExamBlessing>> getExamBlessings() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/exam/blessings',
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      final code = response.data?['code'] as int? ?? 1;
      if (code != 0) return const [];
      final data = response.data?['data'];
      if (data == null || data is! List) return const [];
      return data
          .whereType<Map<String, dynamic>>()
          .map(ExamBlessing.fromJson)
          .where((b) => b.content.trim().isNotEmpty)
          .toList();
    } catch (e) {
      return const [];
    }
  }

  /// 上报当前设置的考试日期（匿名设备标识 + yyyy-MM-dd，用于后台按日统计）
  ///
  /// Returns: true 上报成功，false 失败（调用方不落盘，下次启动重试）
  Future<bool> reportExamDate({
    required String deviceId,
    required String examDate,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/exam/report',
        data: {
          'device_id': deviceId,
          'exam_date': examDate,
        },
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      final code = response.data?['code'] as int? ?? 1;
      return code == 0;
    } catch (e) {
      return false;
    }
  }

  /// 下载 APK 文件
  ///
  /// [downloadUrl] 服务端返回的相对路径（如 "/apks/icao-1.1.0.apk"），
  ///               如果是完整 URL 则直接使用。
  /// [savePath] 本地保存路径
  /// [onProgress] 下载进度回调，参数为 (已接收字节, 总字节)
  ///
  /// APK 下载单独设置 10 分钟超时。
  Future<void> downloadApk(
    String downloadUrl,
    String savePath, {
    void Function(int received, int total)? onProgress,
  }) async {
    // 构建完整 URL
    String fullUrl;
    if (downloadUrl.startsWith('http')) {
      fullUrl = downloadUrl;
    } else {
      fullUrl = '${AppConstants.serverBaseUrl}$downloadUrl';
    }

    // APK 下载使用独立的 Dio 实例，设置更长的超时
    final downloadDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(minutes: 10),
      ),
    );

    try {
      // 优先多线程 Range 分片下载（单连接在跨境链路上易被限速）
      final usedMultiPart = await MultiPartDownloader.download(
        fullUrl,
        savePath,
        onProgress: onProgress,
        dio: downloadDio,
      );
      if (!usedMultiPart) {
        // 小文件 / 不支持 Range / 分片失败 → 回退单连接整包下载
        await downloadDio.download(
          fullUrl,
          savePath,
          onReceiveProgress: onProgress,
          options: Options(
            receiveDataWhenStatusError: true,
          ),
        );
      }
    } finally {
      downloadDio.close();
    }
  }

  /// 关闭 Dio 实例，释放资源
  void dispose() {
    _dio.close();
  }
}

/// ApiClient Provider
///
/// 全局单例，应用生命周期内复用同一个 Dio 实例。
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient();
  ref.onDispose(client.dispose);
  return client;
});

/// 用于文件操作的 HTTP Header 常量
class ApiHeaders {
  ApiHeaders._();

  /// JSON 内容类型
  static const String jsonContentType = 'application/json';

  /// Authorization Bearer 前缀
  static const String bearerPrefix = 'Bearer ';
}
