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
  ///
  /// **v3.0.1 起只读保留**：迁移到多收藏夹后不再读写（供降级回滚）。
  static const String keyFavoritesSortMode = 'favorites_sort_mode';

  // ===== v3.0.1 新增键（统计 / 收藏夹 / 学习设置 / 主题色）=====

  /// 收藏夹数组（String: JSON，`[{id,name,sentenceIds,createdAt}]`）
  static const String keyFavoriteFolders = 'favorite_folders_v3';

  /// 旧收藏数据是否已迁移到 v3 收藏夹（bool，幂等标志）
  static const String keyFavoritesMigrated = 'favorites_migrated_v3';

  /// 每日统计 key 前缀：完整 key 为 `stats_day_yyyy-MM-dd`
  static const String keyStatsDayPrefix = 'stats_day_';

  /// 单句累计统计（String: JSON，`{"12":{"playCount":5,...}}`）
  static const String keyStatsSentences = 'stats_sentences_v1';

  /// 上次计入「进入次数」的时刻（int: epoch 毫秒，用于 30 秒去重）
  static const String keyStatsLastLaunchMs = 'stats_last_launch_ms';

  /// 考试日期（String: "yyyy-MM-dd"）
  static const String keyExamDate = 'exam_date';

  /// 匿名设备标识（String: 随机十六进制串，仅用于考试日期每日上报去重）
  ///
  /// 不包含任何个人信息，也不参与用户数据备份。
  static const String keyDeviceId = 'device_install_id';

  /// 上次成功上报考试日期统计的本地日期（String: "yyyy-MM-dd"）
  static const String keyExamReportDate = 'exam_report_date';

  /// 上次成功上报的考试日期值（String: "yyyy-MM-dd"）
  static const String keyExamReportExamDate = 'exam_report_exam_date';

  /// 考前一日祝福弹窗已展示的日期（String: "yyyy-MM-dd"）
  ///
  /// 保证当天只弹一次；跨天后即使考试日期仍为「明天」（例如改期）可再次触发。
  static const String keyExamBlessingShownDate = 'exam_blessing_shown_date';

  /// 复习阶段开始日（String: "yyyy-MM-dd"）
  static const String keyStageStart = 'stage_start';

  /// 复习阶段结束日（String: "yyyy-MM-dd"）
  static const String keyStageEnd = 'stage_end';

  /// 收藏夹导出内容范围（String: "zh" | "en" | "both"）
  static const String keyExportScope = 'export_scope';

  /// 主题色来源（String: "system" | "preset" | "custom"）
  static const String keyThemeSeedMode = 'theme_seed_mode';

  /// 主题种子色（int: ARGB，仅 preset / custom 有效）
  static const String keyThemeSeedValue = 'theme_seed_value';

  /// 拼装每日统计的存储 key（`stats_day_2026-05-19`）
  static String statsDayKey(String date) => '$keyStatsDayPrefix$date';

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

  /// SharedPreferences 键名：首次使用功能指引是否已看完（bool）
  ///
  /// 只在 `app.dart` 与引导页读写；**不参与用户数据备份**（属于本机状态）。
  static const String keyOnboardingDone = 'onboarding_done';

  /// SharedPreferences 键名：上次手动检查时间戳（int: 毫秒）
  static const String keyLastManualCheckTime = 'last_manual_check_time';

  /// SharedPreferences 键名：已读公告 ID 列表（String: JSON 数组 "[1,3,5]"）
  static const String keyReadAnnouncementIds = 'read_announcement_ids';

  /// 手动检查更新冷却时间（秒）
  static const int manualCheckCooldownSeconds = 120;

  /// 启动自动检查延迟（秒）
  static const int startupCheckDelaySeconds = 5;
}
