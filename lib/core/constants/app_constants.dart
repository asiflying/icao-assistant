/// 全局常量定义
///
/// 包含资源路径、可用倍速列表等应用级常量。
class AppConstants {
  AppConstants._();

  /// 应用名称
  static const String appName = '阿思ICAO助手';

  /// 句子数据 JSON 文件路径
  static const String sentencesJsonPath = 'assets/data/sentences.json';

  /// 音频文件目录
  static const String audioAssetsDir = 'assets/audio/';

  /// 可用播放倍速列表
  static const List<double> availableSpeeds = [0.8, 1.0, 1.2, 1.5];

  /// 默认播放倍速
  static const double defaultSpeed = 1.0;

  /// 默认「播放完暂停后延时」秒数
  static const int defaultPauseThenNextDelay = 5;

  /// SharedPreferences 键名
  static const String keyThemeMode = 'theme_mode';
  static const String keyPlayMode = 'play_mode';
  static const String keySpeed = 'play_speed';

  /// SharedPreferences 键名：「播放完暂停后延时」秒数（int）
  static const String keyPauseThenNextDelay = 'pause_then_next_delay';
  static const String keyLastPlayedIndex = 'last_played_index';
  static const String keyTermsAccepted = 'terms_accepted';

  /// SharedPreferences 键名：排序模式（String: "blueBook" | "level"）
  static const String keySortMode = 'sort_mode';

  /// SharedPreferences 键名：已收藏句子的 blueBookOrder 列表
  /// （String: JSON 数组 "[12,35,88]"）
  static const String keyFavoriteIds = 'favorite_ids';

  /// SharedPreferences 键名：收藏夹排序模式（String: "blueBook" | "level"）
  ///
  /// 与「听音频」一级界面的 [keySortMode] 相互独立，互不影响。
  static const String keyFavoritesSortMode = 'favorites_sort_mode';

  // ===== v3 新增 =====

  /// 后端主机地址（2026-11 由自建服务器迁移至 Cloudflare Workers）
  ///
  /// 可在构建时覆盖，便于测试环境切换：
  ///   flutter build apk --dart-define=API_HOST=https://api.example.com
  static const String serverHost = String.fromEnvironment(
    'API_HOST',
    defaultValue: 'https://ashh.qzz.io',
  );

  /// API 基础 URL
  static String get apiBaseUrl => '$serverHost/api';

  /// APK 下载基础 URL
  static String get apkBaseUrl => '$serverHost/apks';

  /// 服务端根 URL（用于拼接 download_url 相对路径）
  static String get serverBaseUrl => serverHost;

  /// SharedPreferences 键名：上次自动检查日期（String: "yyyy-MM-dd"）
  static const String keyLastAutoCheckDate = 'last_auto_check_date';

  /// SharedPreferences 键名：上次手动检查时间戳（int: 毫秒）
  static const String keyLastManualCheckTime = 'last_manual_check_time';

  /// SharedPreferences 键名：已读公告 ID 列表（String: JSON 数组 "[1,3,5]"）
  static const String keyReadAnnouncementIds = 'read_announcement_ids';

  /// 手动检查更新冷却时间（秒）
  static const int manualCheckCooldownSeconds = 120;

  /// 启动自动检查延迟（秒）
  static const int startupCheckDelaySeconds = 5;
}
