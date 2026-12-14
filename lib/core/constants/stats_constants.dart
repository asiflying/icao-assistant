/// 学习统计口径常量（唯一标准）
///
/// 依据 `docs/prd-v3.0.1-incremental.md` §6 与 `docs/architecture-v3.0.1.md` §8。
///
/// **UI 层不得出现这些数字**：页面只引用本类常量，避免口径散落导致
/// 「同一指标在不同页面用不同阈值」这类难以排查的口径漂移。
class StatsConstants {
  StatsConstants._();

  // ===== 听力时长采集（§6.1）=====

  /// 相邻两次位置采样增量的有效上限（毫秒）。
  ///
  /// 超过即视为用户 seek 造成的跳变，该段丢弃不计入。
  static const int maxPositionDeltaMs = 1500;

  /// 「位置回零」识别阈值：当前位置 ≤ 300ms 且上次位置 ≥ 1000ms，
  /// 视为「从头重新开始播放」（loopCurrent 第二轮 / 完成后重播）。
  static const int restartPosMs = 300;

  /// 见 [restartPosMs]：上一次采样的位置下限。
  static const int restartPrevMs = 1000;

  /// 墙钟防抖系数：墙钟 ≤ Δpos/speed × 1.2 + 250ms。
  ///
  /// 正常采样时 [wallSlewFactor] 不会触顶（每 200ms 采样一次，实测墙钟与
  /// 音频推进基本一致），仅在 isolate 卡顿导致单次采样间隔虚高时兜底，
  /// 避免把「卡顿时间」算成学习时长。
  static const double wallSlewFactor = 1.2;

  /// 见 [wallSlewFactor]：附加容差（毫秒），吸收采样抖动。
  static const int wallSlewExtraMs = 250;

  // ===== 单句收听计次（§6.2）=====

  /// 阈值 = 音频总时长 × 0.5。
  static const double thresholdFactor = 0.5;

  /// 阈值下限（毫秒）：短句也不至于一点即 +
  static const int minThresholdMs = 2000;

  /// 阈值上限（毫秒）：长句累计到 5 秒即算听过
  static const int maxThresholdMs = 5000;

  /// 总时长未知（尚未 setAsset 完成）时采用的固定阈值
  static const int unknownThresholdMs = 3000;

  // ===== 进入软件次数（§6.3）=====

  /// 前后台切换去重窗口：距上次计数 < 30s 不重复计数。
  static const int launchDedupMs = 30000;

  // ===== 落盘（§6.1）=====

  /// 内存累计后写盘的最小间隔：崩溃最多丢 5 秒数据。
  static const int flushIntervalMs = 5000;

  // ===== 学习天数（§6.5）=====

  /// 当日听力时长达到该秒数才计入「学习天数」（过滤误触）。
  static const int studyDayMinSeconds = 10;

  // ===== 备考日历热力档位（R-15）=====

  /// 第 1 档上限（分钟）：0 < 时长 ≤ 10 分钟
  static const int calendarLevel1MaxMinutes = 10;

  /// 第 2 档上限（分钟）：10 < 时长 ≤ 30 分钟
  static const int calendarLevel2MaxMinutes = 30;

  /// 第 1/2/3 档填充色的 primary alpha（0 档无填充）。
  ///
  /// 只调 alpha 不换色，保证浅色/深色主题与任意种子色下都能与
  /// `onSurface` 文字形成可辨对比，无需硬编码颜色。
  static const double calendarLevel1Alpha = 0.18;
  static const double calendarLevel2Alpha = 0.42;
  static const double calendarLevel3Alpha = 0.72;

  // ===== 报告（§5.3）=====

  /// 「听得最多的句子 Top N」
  static const int topSentenceLimit = 5;

  /// 报告屏 2 的换算基准：相当于每天练 30 分钟练了多少天。
  static const int reportDailyGoalMinutes = 30;

  // ===== 收藏夹（R-01）=====

  /// 收藏夹名称长度下限（有效字符数）
  static const int minFolderNameLength = 1;

  /// 收藏夹名称长度上限
  static const int maxFolderNameLength = 20;
}
