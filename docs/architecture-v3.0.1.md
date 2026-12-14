# 阿思ICAO助手 v3.0.1 增量系统设计（Architecture Delta）

> 文档性质：**增量架构设计**（仅覆盖 v3.0.1 变更域，不重述 v2.1.0 全量架构）
> 版本：`2.1.0+9` → **`3.0.1+10`**
> 上游依据：`docs/prd-v3.0.1-incremental.md`（数据口径与迁移策略为唯一权威）
> 代码基线：`lib/`（Flutter 3.44.4 / Dart 3.12.2 / Riverpod 2.5 `Notifier` / go_router 14）
> 图例文件：`docs/class-diagram-v3.0.1.mermaid`、`docs/sequence-diagram-v3.0.1*.mermaid`

---

## 0. 阅读指引

| 角色 | 必读章节 |
|---|---|
| 工程师 | §1 决策、§2 文件清单、§3 数据契约、§6 依赖、§7 任务列表、§8 共享知识 |
| 评审 | §1 决策、§5 假设、§9 风险、§10 易错点 |
| 测试 | §3 数据契约、§4 时序、§7 验收点、§9 回归点 |

**本版不改动（硬边界，改动即为缺陷）**：`lib/services/audio_handler.dart`（灵动岛平滑外推）、`lib/services/update_service.dart`、`lib/services/announcement_service.dart`、`lib/features/feedback/*`、`lib/features/terms/*`、播放器 `_holdPosition / _isDragging / _completed` 三个抑制标志的**既有语义**。

---

## 1. 实现方案与关键决策

### 1.1 技术难点与选型

| 难点 | 本质 | 方案 |
|---|---|---|
| 播放器 `state.position` 被三个标志抑制 | UI 抑制标志会让 `state.position` 停顿/冻结，**不能作为计时依据** | 采集器直接订阅 `AudioPlayerNotifier.player` 的**原生** `positionStream`（只读，不改播放器） |
| 一句可属多夹 + 夹内有序 + 播放器索引语义 | `currentIndex` 是「当前列表内位置」，列表一变索引即失效 | 播放源扩为 `PlaylistSource.folder` + `currentFolderId`，索引按 `(source, folderId, index)` 三元组提交，重定位一律用 `blueBookOrder` |
| 统计维度多（日/7 天/阶段/小时/难度/Top5） | 日聚合无法反推分布 | 日记录**扩展** `hourlySeconds` + `sentenceCounts`（受控扩展，见 D5） |
| 5 秒落盘 + 365 天数据量 | 单 blob 每 5s 全量重写会抖 | **一天一 key**（`stats_day_yyyy-MM-dd`），落盘只重写当日 + 句子级 blob |
| Word 导出且零新增重依赖 | 需要 ZIP + OOXML | `archive`（已在 lock，提为 direct）+ `xml`（已在 lock，提为 direct）手写最小 OOXML |
| 主题色三态覆盖系统动态色 | `DynamicColorBuilder` 无条件注入 | seed 优先级在 `app.dart` 决策，选预设/自定义时**不向 `AppTheme` 传 dynamic** |

### 1.2 关键决策表（D1–D12）

| ID | 决策 | 结论与理由 |
|---|---|---|
| **D1** | 收藏夹模型 | 新增 `FavoriteFolder{id,name,sentenceIds(有序),createdAt}`；`FoldersState{folders, isLoaded, allOrders}`；`allOrders` = 各夹并集，供星标「实心」判定（R-02④）。`FoldersNotifier` 替换 `FavoritesNotifier`，**保持 provider 名 `favoritesProvider`** 以减少改动面 |
| **D2** | 播放源兼容策略（**核心**） | `PlaylistSource` 由 `{all, favorites}` 改为 `{all, folder}`；`fromString('favorites') → PlaylistSource.folder`（旧深链仍可用）。`AudioPlayerState` 新增 `String? currentFolderId`（默认 `'default'`）。`playIndex(index, {source, folderId})`。播放列表经 `folderSentencesProvider(folderId)`（`Provider.family`，按 `folder.sentenceIds` 顺序映射并过滤失效 ID）。`_currentPlaylist()` 的 `folder` 分支读该 family。**`favoriteSentencesProvider` 删除**，其"收藏夹页面数据源"职责由 family 承接 |
| **D3** | 夹切换 / 内容变化后的索引重定位 | 监听 `favoritesProvider`（**整态**，不是 family）→ `_onFoldersChanged()`：当前句仍在新列表 → 按 `blueBookOrder` 重定位；不在 → **保持 `currentIndex` 不动、继续播完**（沿用既有"取消收藏不打断"语义）；夹被删除 → 回落 `'default'`。`playNext/playPrevious` 维持"越界即 return（不循环）"。时序见 `sequence-diagram-v3.0.1-playlist.mermaid` |
| **D4** | 统计采集锚点 | `StatsCollector` 订阅 **`notifier.player.positionStream`（原生流）** + `processingStateStream`，另监听 `audioPlayerProvider` 取 `currentSentence`，监听 `settingsProvider` 取实时 `speed`。原生流不受 `_holdPosition/_isDragging/_completed` 影响，天然覆盖后台播放、`loopCurrent` 重播、seek。**不修改播放器任何逻辑**（仅在 `AudioPlayerState` 加字段、在 `playIndex` 加参数） |
| **D5** | 统计存储结构 | `stats_day_{date}` 每日一 key：`{listeningSeconds, launchCount, sentenceCount, hourlySeconds{}, sentenceCounts{}}`；`stats_sentences_v1` 单 blob：`{order:{playCount,lastPlayedAt}}`。**受控扩展说明**：PRD §6.8 只列 4 字段，但 R-16 屏 5（按小时最大时长）与屏 3（去重句数）、报告屏 6（按 level 计次）无法由日聚合反推，故在日记录追加 `hourlySeconds` 与 `sentenceCounts`（**不删改既有 4 字段语义**）。同一计次事件同时写两处，保证一致 |
| **D6** | 时长口径 | 计入条件严格按 §6.1：`isPlaying == true` 且 `0 < Δpos ≤ 1500ms`；本段时长取**实测墙钟**，并加防抖上限 `wall = min(实测, Δpos/speed × 1.2 + 250ms)`（防止 isolate 卡顿导致虚增；正常采样时不会触顶）。seek/回退/暂停/缓冲/pauseThenNext 等待窗自动落空。倍速天然按墙钟（0.8x 播 10s 音频 → Δpos=10s，实测 wall≈12.5s ✓）。跨零点按 `[段起始, 段起始+wall)` 与零点求交切分 |
| **D7** | 单句会话语义 | `T = clamp(总时长×0.5, 2s, 5s)`，总时长未知取 3s。会话起点：① `blueBookOrder` 变化；② `processingState == completed` 后首个累计样本；③ 位置回零（`pos ≤ 300ms` 且上次 `pos ≥ 1000ms`）。会话内累计 `_sessionAccumMs`（暂停不重置），达 T 时 **+1 且置 `_sessionCounted`**（会话内最多 +1） |
| **D8** | 进入次数埋点位置 | 在 **`lib/app.dart` 的 `_AppState`** 上 `with WidgetsBindingObserver`（**不放 `main.dart`**）：① `main.dart` 只做容器/AudioService 初始化，不应耦合统计；② `App` 是全局唯一常驻 Widget，`initState → 冷启动计一次`、`didChangeAppLifecycleState(resumed) → 回前台计一次` 语义天然对齐；③ `ConsumerState` 自带 `ref`，可直接 `ref.read(statsProvider.notifier).recordLaunch()`；④ 每次进程只有一份 Widget 树，双端行为一致。30s 去重用持久化 `stats_last_launch_ms` |
| **D9** | 首页路由 | `/quote` **路径不变**（保住 `initialLocation` 与深链），仅替换 builder 为 `HomeDashboardPage`；`quote_page.dart` 删除，内容并入 `home/widgets/quote_card.dart`。Tab1 文案「一言」→「首页」，图标 → `Icons.home_outlined / Icons.home`（窄屏 `NavigationDestination` 与宽屏 `_RailItem` 两处同步） |
| **D10** | 主题色优先级 | `ThemeSettings{ mode, seedMode, seedColor }`；`SeedMode{ system, preset, custom }`，默认 `system`。`AppTheme.light/darkTheme(ColorScheme? dynamic, {Color? seed})`：`seed != null` → `fromSeed(seed)` 优先；否则 `dynamic ?? 蓝色`。`app.dart` 只在 `seedMode == system` 时传 `lightDynamic/darkDynamic`（→ 用户选预设/自定义时系统动态色被禁用）。亮暗用**同一 seed** 分别 `fromSeed(brightness:)` |
| **D11** | Word 导出 | `DocxBuilder`（纯函数：数据 → `Uint8List`）+ `ExportService`（路径/命名/错误分类/打开）。内容范围取 `studySettings.exportScope`。目录：Android `getApplicationDocumentsDirectory()/导出/`；Windows 同 API（= `Documents`）`/ICAO助手/导出/`。导出成功后用 `open_filex` 打开（主理人已拍板支持"打开文件"），失败仅保留路径 + 复制 |
| **D12** | 单文件行数 | 所有新页面主体 ≤400 行；组件落 `features/*/widgets/`，每文件一个公开 widget（除 trivial 私有小件）。设置页由 `settings_page.dart`（组合器，≤150 行）+ 6 个 section 组件构成 |

### 1.3 数据流总览

```
AudioPlayer(原生 positionStream)
        │ (只读订阅)
        ▼
StatsCollector ──► StatsStore(内存 + SharedPreferences)
                        │ snapshot()
                        ▼
                  StatsNotifier ──► StatsAggregator(纯函数)
                        │                    │
                        ▼                    ▼
              首页概览 / 统计页 / 报告页（RangeStats）
```

---

## 2. 文件清单

### 2.1 新增（40 个）

| # | 路径 | 职责 |
|---|---|---|
| 1 | `lib/core/constants/stats_constants.dart` | 统计口径常量（阈值、窗口、色阶、去重窗口、落盘间隔） |
| 2 | `lib/core/utils/date_util.dart` | `dateOnly / formatDate(yyyy-MM-dd) / parseDate / dayDiff / weekdayLabel / monthGrid / monthTitle`（不引入 intl） |
| 3 | `lib/core/utils/format_util.dart` | 时长格式化（`H:MM:SS` / `MM:SS` / 「X 分钟」）、次数文案、百分比 |
| 4 | `lib/data/models/favorite_folder.dart` | `FavoriteFolder` 模型 + JSON 编解码 + 名称清洗/去重 |
| 5 | `lib/data/models/stats_models.dart` | `DailyStats` / `SentenceStats` / `RangeStats` |
| 6 | `lib/data/models/study_settings.dart` | `StudySettings` + `ExportScope` 枚举 |
| 7 | `lib/data/models/theme_settings.dart` | `ThemeSettings` + `SeedMode` + 6 预设色板常量 |
| 8 | `lib/services/stats_store.dart` | 统计持久化（日 key / 句子 blob / launch 去重 / flush 节流 / clearAll） |
| 9 | `lib/services/stats_collector.dart` | 原生 positionStream 采集、会话语义、跨零点切分、5s 落盘 |
| 10 | `lib/services/stats_aggregator.dart` | 纯函数聚合（日/7 天/阶段/学习天数/最长连续/Top5/最佳时段） |
| 11 | `lib/services/docx_builder.dart` | 最小 OOXML 生成（4 个必需 part）→ `Uint8List` |
| 12 | `lib/services/export_service.dart` | 目录解析、文件名去重、写盘、错误分类、`open_filex` 打开 |
| 13 | `lib/providers/folders_provider.dart` | `FoldersNotifier` / `favoritesProvider` / `folderSentencesProvider` / 旧数据迁移 |
| 14 | `lib/providers/stats_provider.dart` | `StatsNotifier` + 派生（今日/7 天/阶段/学习天数/Top5） |
| 15 | `lib/providers/study_settings_provider.dart` | 考试日期 / 阶段区间 / 导出范围 |
| 16 | `lib/providers/clock_provider.dart` | 本地日期（60s tick 仅在跨天才换值），供倒计时/日历刷新 |
| 17 | `lib/features/home/home_dashboard_page.dart` | 首页主体（滚动容器 + 区块编排） |
| 18 | `lib/features/home/widgets/quote_card.dart` | 紧凑一言卡（换一条 / 骨架线 / 兜底文案） |
| 19 | `lib/features/home/widgets/exam_countdown_card.dart` | 考试倒计时卡（未设置 → 引导按钮） |
| 20 | `lib/features/home/widgets/study_calendar_card.dart` | 备考日历（月视图 + 4 档热力 + 图例 + 切月/今天） |
| 21 | `lib/features/home/widgets/calendar_day_sheet.dart` | 点选某日 → 当日详情 BottomSheet |
| 22 | `lib/features/home/widgets/stats_overview_card.dart` | 8 项指标 2×4 + 「查看详情」 |
| 23 | `lib/features/home/widgets/report_entry_card.dart` | 报告入口卡 |
| 24 | `lib/features/stats/stats_page.dart` | 统计详情页（三段 SegmentedButton） |
| 25 | `lib/features/stats/widgets/stats_metric_grid.dart` | 指标网格（复用首页口径） |
| 26 | `lib/features/stats/widgets/week_bar_chart.dart` | 近 7 天竖条（最高为满高基准） |
| 27 | `lib/features/stats/widgets/top_sentences_section.dart` | Top5（可点播放，跳 `/detail`） |
| 28 | `lib/features/report/report_page.dart` | 报告 PageView + 页码指示 + 完成 |
| 29 | `lib/features/report/report_data.dart` | 报告数据装配（8 屏 `SlideSpec`，含兜底文案） |
| 30 | `lib/features/report/widgets/report_slide.dart` | 单屏卡片骨架（eyebrow / 大数字 / 标题 / 副文案） |
| 31 | `lib/features/favorites/folder_detail_page.dart` | 收藏夹详情（ReorderableListView + 导出 + 一键重排 + 撤销） |
| 32 | `lib/features/favorites/widgets/folder_tile.dart` | 收藏夹列表行（名称 + 句数 + ⋮ 菜单） |
| 33 | `lib/features/favorites/widgets/folder_edit_dialog.dart` | 新建/重命名对话框（1–20 字校验） |
| 34 | `lib/features/favorites/widgets/folder_delete_dialog.dart` | 删除二次确认（含名称与句数） |
| 35 | `lib/features/favorites/widgets/export_result_dialog.dart` | 导出成功/失败/进行中对话框 |
| 36 | `lib/features/audio_detail/widgets/favorite_folder_sheet.dart` | 播放页星标 → 收藏夹复选 BottomSheet（含新建入口） |
| 37 | `lib/features/settings/widgets/seed_color_picker_sheet.dart` | 预设色板 + HSV 滑块 + HEX 输入（实时预览） |
| 38 | `lib/features/settings/widgets/appearance_section.dart` | 外观分组：主题模式 RadioGroup + 主题色三选一 |
| 39 | `lib/features/settings/widgets/playback_sections.dart` | 播放模式分组 + 倍速分组（自 `settings_page.dart` 迁出） |
| 40 | `lib/features/settings/widgets/study_sections.dart` | 学习与考试 / 导出范围 / 统计数据（清除入口）三个分组 |

> 设置页为控制单文件 ≤400 行而拆为 3 个 section 文件（每个 <200 行），`settings_page.dart` 仅做组合。

### 2.2 修改（15 个）

| # | 路径 | 改动 |
|---|---|---|
| 1 | `pubspec.yaml` | `version: 3.0.1+10`；`archive: ^4.0.9`、`xml: ^7.0.1` 提为 direct main |
| 2 | `lib/core/constants/app_constants.dart` | 新增 11 个 key（见 §3.3） |
| 3 | `lib/data/models/sentence_model.dart` | `PlaylistSource` 改 `{all, folder}` + `fromString` 兼容 `'favorites'` |
| 4 | `lib/core/theme/app_theme.dart` | `lightTheme/darkTheme` 增加 `{Color? seed}` 形参，seed 优先 |
| 5 | `lib/providers/theme_provider.dart` | 状态由 `ThemeModePreference` → `ThemeSettings`；新增 `setSeed` |
| 6 | `lib/providers/audio_player_provider.dart` | `AudioPlayerState` + `currentFolderId`；`playIndex(..., folderId)`；`_currentPlaylist` 走 family；`_onFavoriteListChanged` → `_onFoldersChanged` |
| 7 | `lib/app.dart` | 混入 `WidgetsBindingObserver`（冷启动 + resumed 计次）；`AppTheme` 传 seed / 条件传 dynamic |
| 8 | `lib/main.dart` | 启动预热 `statsCollectorProvider`（一行 `container.read(...)`），其余流程不变 |
| 9 | `lib/routing/app_router.dart` | `/quote` → `HomeDashboardPage`；新增 `/stats`、`/report`、`/favorites/:folderId`；`/detail` 解析 `folder` 参数 |
| 10 | `lib/features/home/home_page.dart` | Tab1 文案「首页」+ 图标 home（窄屏 destinations、宽屏 `_RailItem` 两处） |
| 11 | `lib/features/favorites/favorites_page.dart` | 重写为**收藏夹列表页**（新建/重命名/删除/进入详情）+ 空态 |
| 12 | `lib/features/audio_detail/audio_detail_page.dart` | 星标 → BottomSheet；显示「听过 N 次」；`folderId` 透传给 `playIndex` |
| 13 | `lib/features/audio_list/widgets/sentence_list_tile.dart` | `source=folder&folder=<id>` 路由；新增 `playCount` 展示；`isFavorite` 语义改并集 |
| 14 | `lib/features/audio_list/audio_list_page.dart` | 星标判定改 `allOrders`；其余不变 |
| 15 | `lib/features/settings/settings_page.dart` | 重组为 6 分组组合器（≤150 行） |

### 2.3 删除（2 个）

| 路径 | 原因 |
|---|---|
| `lib/features/quote/quote_page.dart` | 内容并入 `home/widgets/quote_card.dart`；`/quote` 路由改指 `HomeDashboardPage` |
| `lib/providers/favorites_provider.dart` | 被 `providers/folders_provider.dart` 取代；`favoriteSentencesProvider` 一并移除（改由 `folderSentencesProvider` family 承接） |

---

## 3. 数据模型与接口

### 3.1 类图

见 `docs/class-diagram-v3.0.1.mermaid`（含 `FavoriteFolder / DailyStats / SentenceStats / RangeStats / StatsStore / StatsCollector / StatsAggregator / DocxBuilder / ExportService / FoldersNotifier / StatsNotifier / StudySettingsNotifier / ThemeNotifier`）。

### 3.2 JSON / 存储结构（实现唯一依据）

**A. 收藏夹** — key `favorite_folders_v3`（String）
```json
[
  {"id":"default","name":"我的收藏","sentenceIds":[12,35,88],"createdAt":1747651200000}
]
```
- `id`：`default` 固定为默认夹；新建用 `f${epochMs}`；删除 `default` 后不再自动重建（R-01⑤）。
- `sentenceIds`：**顺序即用户拖拽顺序**；新句追加末尾；失效 ID **保留**（导出时跳过并计数）。

**B. 每日统计** — key `stats_day_yyyy-MM-dd`（String，一天一 key）
```json
{
  "listeningSeconds": 754,
  "launchCount": 3,
  "sentenceCount": 48,
  "hourlySeconds": {"20": 480, "21": 274},
  "sentenceCounts": {"12": 3, "45": 1}
}
```
- 日期由 key 推导，不在 value 内重复（避免不一致）。
- `sentenceCount == Σ sentenceCounts.values`（同一事件双写，恒等）。
- `hourlySeconds` 仅写非零小时。

**C. 单句累计** — key `stats_sentences_v1`（String）
```json
{"12": {"playCount": 5, "lastPlayedAt": 1747651200000}}
```

**D. 学习设置** — `exam_date` / `stage_start` / `stage_end`（`yyyy-MM-dd`）、`export_scope`（`zh|en|both`）

**E. 主题** — `theme_seed_mode`（`system|preset|custom`）、`theme_seed_value`（int ARGB）

### 3.3 SharedPreferences key 全集

| key | 类型 | 版本 | 说明 |
|---|---|---|---|
| `theme_mode` | String | 既有 | system/light/dark（**不改**） |
| `play_mode` / `play_speed` / `pause_then_next_delay` | String/Double/Int | 既有 | 播放偏好（不改） |
| `last_played_index` | Int | 既有 | 全量列表上次位置（**仅 `source==all` 时写**，逻辑保留） |
| `terms_accepted` | Bool | 既有 | 条款 |
| `sort_mode` | String | 既有 | 听音频排序 |
| `last_auto_check_date` / `last_manual_check_time` / `read_announcement_ids` | String/Int/String | 既有 | 更新/公告（不改） |
| `favorite_ids` | String(JSON) | **旧，只读保留** | 迁移后不删不写（降级回滚用） |
| `favorites_sort_mode` | String | **旧，只读保留** | 同上 |
| `favorite_folders_v3` | String(JSON) | 新增 | 收藏夹数组 |
| `favorites_migrated_v3` | Bool | 新增 | 迁移幂等标志 |
| `stats_day_yyyy-MM-dd` | String(JSON) | 新增 | 每日统计（前缀 `stats_day_`） |
| `stats_sentences_v1` | String(JSON) | 新增 | 单句累计 |
| `stats_last_launch_ms` | Int | 新增 | 进入次数 30s 去重时间戳 |
| `exam_date` | String | 新增 | 考试日期 |
| `stage_start` / `stage_end` | String | 新增 | 复习阶段区间（可空） |
| `export_scope` | String | 新增 | zh/en/both（默认 both） |
| `theme_seed_mode` | String | 新增 | system/preset/custom（默认 system） |
| `theme_seed_value` | Int | 新增 | ARGB（仅 preset/custom） |

> **常量落点**：以上全部进 `AppConstants`（沿用现有集中管理约定），口径数值进 `StatsConstants`。

### 3.4 关键接口签名

```dart
// ---------- lib/data/models/favorite_folder.dart ----------
class FavoriteFolder {
  final String id;
  final String name;          // 落库前 trim，空 → '未命名收藏夹'，重名 → '名称(2)'
  final List<int> sentenceIds;
  final DateTime createdAt;
  factory FavoriteFolder.fromJson(Map<String, dynamic> json);
  Map<String, dynamic> toJson();
  FavoriteFolder copyWith({String? name, List<int>? sentenceIds});
}

// ---------- lib/providers/folders_provider.dart ----------
class FoldersState {
  final List<FavoriteFolder> folders;   // 创建时间升序
  final bool isLoaded;
  final Set<int> allOrders;             // 并集 → 星标实心判定
  bool get isEmpty;
  FavoriteFolder? folderOf(String id);
  static const String defaultFolderId = 'default';
}

class FoldersNotifier extends Notifier<FoldersState> {
  Future<FavoriteFolder> create(String name);          // 自动重名加序号
  Future<void> rename(String id, String name);
  Future<void> remove(String id);                      // 二次确认由 UI 负责
  Future<void> reorder(String id, int oldIndex, int newIndex);
  Future<List<int>> sortBy(String id, SortMode mode);  // 返回旧顺序供撤销
  Future<void> restoreOrder(String id, List<int> old);
  Future<void> addSentence(String folderId, int order);      // 追加末尾
  Future<void> removeSentence(String folderId, int order);
  Future<void> toggleSentence(String folderId, int order);
  bool isInAnyFolder(int order);
}

final favoritesProvider = NotifierProvider<FoldersNotifier, FoldersState>(...);
final folderSentencesProvider = Provider.family<List<Sentence>, String>((ref, folderId) { ... });
final favoritedOrdersProvider = Provider<Set<int>>((ref) => ref.watch(favoritesProvider.select((s) => s.allOrders)));

// ---------- lib/providers/audio_player_provider.dart（改动点） ----------
class AudioPlayerState {
  final String? currentFolderId;   // 新增：仅在 playlistSource == folder 时有意义
}
Future<void> playIndex(int index, {PlaylistSource? source, String? folderId});
List<Sentence> _currentPlaylist();   // folder → ref.read(folderSentencesProvider(currentFolderId ?? 'default'))
void _onFoldersChanged(FoldersState next);

// ---------- lib/services/stats_store.dart ----------
class StatsStore {
  bool get isLoaded;
  Future<void> load();
  DailyStats? daily(String date);
  Map<String, DailyStats> get days;
  SentenceStats? sentence(int order);
  Map<int, SentenceStats> get sentences;
  void addListening(DateTime segmentStart, int ms);   // 内部按天/按小时切分
  bool incrementLaunch(DateTime at);                  // 返回是否真的计数（30s 去重）
  void incrementSentence(int order, DateTime at);
  Future<void> flushIfNeeded();                       // ≥5s 才写
  Future<void> flush({bool force = false});
  Future<void> clearAll();                            // 清日 key + 句子 blob，保留设置
}

// ---------- lib/services/stats_collector.dart ----------
class StatsCollector {
  StatsCollector({required StatsStore store, required AudioPlayer Function() player,
                  required AudioPlayerState Function() playerState,
                  required double Function() speed, required void Function() onFlushed});
  void attach();                              // 订阅原生流
  void onSentenceChanged();                   // 由 provider 监听触发
  Future<void> onLifecyclePaused();            // force flush
  void dispose();
}

// ---------- lib/services/stats_aggregator.dart（全静态纯函数） ----------
class StatsAggregator {
  static RangeStats range(Map<String, DailyStats> days, DateTime from, DateTime to);
  static RangeStats today(Map<String, DailyStats> days, DateTime now);
  static RangeStats recent7(Map<String, DailyStats> days, DateTime now);   // 含今日的滚动 7 日
  static RangeStats stage(Map<String, DailyStats> days, StudySettings s, DateTime now);
  static int learningDays(Map<String, DailyStats> days);                  // ≥10s 的天数
  static int maxStreak(Map<String, DailyStats> days);                      // 最长连续
  static List<MapEntry<int,int>> topN(Map<int,int> counts, int n);         // 次数降序、同次数编号升序
  static int? bestHour(Map<int,int> hourSeconds);                          // 累计时长最大的小时
}

// ---------- lib/services/docx_builder.dart ----------
class DocxBuilder {
  static Uint8List build({
    required FavoriteFolder folder,
    required List<Sentence> sentences,   // 已按夹内顺序、已过滤失效
    required ExportScope scope,
    required DateTime generatedAt,
  });
}

// ---------- lib/services/export_service.dart ----------
enum ExportError { noSpace, noPermission, busy, emptyFolder, unknown }
class ExportResult { final bool ok; final String? path; final int skipped; final ExportError? error; }
class ExportService {
  Future<ExportResult> exportFolder(FavoriteFolder folder, List<Sentence> all, ExportScope scope);
  Future<Directory> resolveDirectory();               // 平台差异见 D11
  String buildFileName(String folderName, DateTime day, Set<String> taken);
  ExportError classifyError(Object e);                // errno 28/13/32·26 → 分类
  Future<bool> openFile(String path);                 // open_filex，失败返回 false
}

// ---------- lib/providers/stats_provider.dart ----------
class StatsState { final bool isLoaded; final Map<String,DailyStats> days; final Map<int,SentenceStats> sentences; }
class StatsNotifier extends Notifier<StatsState> {
  Future<void> reloadFromDisk();
  void refresh();                                     // 同步取 store 快照（collector flush 后调）
  Future<void> recordLaunch();                        // 30s 去重；计入当日 launchCount
  Future<void> clearAll();                            // 清统计 → refresh
}
final statsProvider = NotifierProvider<StatsNotifier, StatsState>(...);
final todayStatsProvider = Provider<RangeStats>((ref) => ...);
final recent7StatsProvider = Provider<RangeStats>((ref) => ...);
final stageStatsProvider = Provider<RangeStats>((ref) => ...);
final learningDaysProvider = Provider<(int total, int streak)>((ref) => ...);
```

### 3.5 报告屏规格（数据来源与兜底）

| 屏 | 主值 | 副文案 | 数据 | 兜底 |
|---|---|---|---|---|
| 1 封面 | `共坚持 N 天` | 阶段区间 + 生成日期（阶段未设 → 「全部学习记录」） | `learningDays` | `N=0` → 「从今天开始」 |
| 2 总时长 | `X 小时 Y 分` | 「相当于每天 30 分钟练了 Z 天」 | `stage.listening` | 0 → 「还没有记录」 |
| 3 总句数 | `共听了 N 句` | 「涉及 M 句不同内容」 | `sentenceCount` / `distinctSentences` | 0 → 「去听一句吧」 |
| 4 学习天数 | `N 天有练习记录` | 「最长连续 M 天 · 累计进入 K 次」 | `studyDays` / `maxStreak` / `launchCount` | 0 同上 |
| 5 时段偏好 | `20:00–21:00` | 「你最常在这个时段练习」 | `bestHour` | null → 「还没形成固定时段」 |
| 6 难度偏好 | `Level 3` | 「X 句 · 占比 Y%」 | `countsByOrder` ⋈ `Sentence.level` | 空 → 「还没有偏好数据」 |
| 7 阶段日均 | `日均 X 分钟` | 「日均 Y 句 · 比近 7 天高/低/持平」 | 阶段日均 vs 7 天日均 | 阶段天数 0 → 用有记录天数 |
| 8 结尾 | `继续加油` | [完成][回到首页] | — | — |

**全局兜底**：`stage.days == 0 && learningDays == 0` → 报告只显示**单屏**「还没有学习记录，去听一句吧」（R-06 §8）。

---

## 4. 关键流程时序

| 图 | 文件 | 覆盖 |
|---|---|---|
| 流程 1 | `docs/sequence-diagram-v3.0.1.mermaid` | 统计时长采集与落盘（含会话语义、seek 排除、跨零点、5s 落盘、后台 flush） |
| 流程 2 | `docs/sequence-diagram-v3.0.1-export.mermaid` | 收藏夹导出 Word（空夹拦截、失效跳过、命名去重、错误分类、打开文件） |
| 流程 3 | `docs/sequence-diagram-v3.0.1-playlist.mermaid` | 收藏夹播放源与索引重定位（不循环 / 取消不打断） |

### 4.1 采集伪代码（供实现直接对照，可直接作为 `stats_collector.dart` 骨架）

```dart
void _onPosition(Duration pos) {
  final s = _playerState();
  final now = DateTime.now();
  if (s.currentSentence == null) { _anchor(pos, now); return; }

  // 会话边界③：位置回零（loop 重播 / 完成后重播）
  if (pos.inMilliseconds <= kRestartPosMs && _lastPosMs >= kRestartPrevMs) {
    _startSession(s.currentSentence!.blueBookOrder, s.duration);
  }

  if (s.isPlaying && !_sessionEnded) {
    final dPos = pos.inMilliseconds - _lastPosMs;
    if (dPos > 0 && dPos <= kMaxPositionDeltaMs) {
      final measured = now.difference(_lastTickAt).inMilliseconds;
      final speed = _speed() <= 0 ? 1.0 : _speed();
      final ceiling = (dPos / speed * kWallSlewFactor).round() + kWallSlewExtraMs;
      final wall = measured < 0 ? 0 : (measured > ceiling ? ceiling : measured);
      _store.addListening(_lastTickAt, wall);          // 内部按天/小时切分
      _sessionAccumMs += wall;
      if (!_sessionCounted && _sessionAccumMs >= _thresholdMs) {
        _sessionCounted = true;
        _store.incrementSentence(s.currentSentence!.blueBookOrder, now);
      }
    }
    // dPos <= 0（seek 回退）或 > 1500ms（seek 跳变）→ 仅更新锚点，不计
  }
  _anchor(pos, now);
  unawaited(_store.flushIfNeeded());   // 内部 5s 节流
}

void _onProcessingState(ProcessingState st) {
  if (st == ProcessingState.completed) _sessionEnded = true;  // 下一累计样本即新会话
}

void _startSession(int order, Duration duration) {
  _sessionEnded = false;
  _sessionAccumMs = 0;
  _sessionCounted = false;
  final d = duration.inMilliseconds;
  _thresholdMs = d > 0
      ? (d * kThresholdFactor).round().clamp(kMinThresholdMs, kMaxThresholdMs)
      : kUnknownDurationThresholdMs;
}
```

> `_sessionEnded` 在**重新开始累计**时置回 `false` 并重置计数（即 `_startSession`），因此 `loopCurrent` 每完整一轮都各 +1（R-05⑤）。
> 暂停/恢复不触发 `_startSession` → 累计不重置（§6.2「暂停再继续，累计不重置」）。

---

## 5. 待确认与假设（UNCLEAR）

| # | 问题 | 本设计采用 | 影响面 |
|---|---|---|---|
| A1 | PRD §6.1 倍速示例表述不一致（0.8x「10 秒音频计 12.5s」vs 1.5x「10 秒计 10s」） | 统一按**墙钟实测**（与「按墙钟计」字面一致）：0.8x 播 10s 音频 → Δpos=10s、wall≈12.5s；1.5x 播 15s 音频耗时 10s → 计 10s | 统计时长 |
| A2 | §6.8 未列小时分布与当日句次明细 | 日记录**追加** `hourlySeconds` / `sentenceCounts`，不改既有 4 字段语义（见 D5，理由：屏 3/5/6 无法从日聚合反推） | 存储结构 |
| A3 | 旧数据迁移需按 `levelOrder` 排序，但句子数据异步加载 | 迁移时直接 `SentenceRepository.loadSentences()`（一次性）；读取失败则本次以 `blueBook` 升序内存运行且**不设迁移标志**，下次启动重试（不阻塞启动、顺序最终正确） | 迁移 |
| A4 | 「会话边界③循环重播」的识别阈值 | 位置 `≤300ms` 且上一采样 `≥1000ms` 视为从头开始；亦用 `completed` 事件兜底 | 单句计数 |
| A5 | 条款未接受时是否计入「进入次数」 | **计入**（用户确实进入了 App）；如需改为仅接受后计数，只需在 `app.dart` 一处加 `&& _termsAccepted` 条件 | 进入次数 |
| A6 | macOS/Linux 导出目录 | 本版仅 Android + Windows；其他平台回落到 `getApplicationDocumentsDirectory()/ICAO助手/导出/` | 导出 |
| A7 | 报告「阶段未设置」时区间 | 取 `min(有记录日) ~ 今日`（全部历史），封面副标题标注「全部学习记录」 | 报告 |
| A8 | 学习天数门槛 10s | 采用 `StatsConstants.studyDayMinSeconds = 10`（可调常量） | 统计 |
| A9 | 「复制路径」在 Android 为应用私有目录，用户无法用文件管理器直接访问 | 保留「复制路径」，同时提供「打开文件」（主理人已拍板），失败时提示可分享 | 导出 UX |

---

## 6. 依赖包变更

| 包 | 变更 | 版本 | 说明 |
|---|---|---|---|
| `archive` | transitive → **direct main** | `^4.0.9` | 已在 `pubspec.lock`（`hosted/pub.flutter-io.cn/archive-4.0.9` 已缓存），离线可解析。用于 `Archive` + `ZipEncoder().encodeBytes()` |
| `xml` | transitive → **direct main** | `^7.0.1` | 已在 lock 与缓存。用 `XmlBuilder` 生成 `word/document.xml`，天然保证 XML 转义 |
| `open_filex` | 已有 | `^4.7.0` | 复用（Android `FileProvider` 已在 `AndroidManifest.xml` 配置） |
| `path_provider` | 已有 | `^2.1.4` | 复用 |

**不新增**：`intl`（日期/时长格式化自写，仅需 `yyyy-MM-dd` 与中文星期）、`docx_template`/`office`（按主理人要求手写 OOXML）、任何数据库包。
**升级注意**：`archive 4.x` 与 3.x API 不同 —— 用 `ArchiveFile.bytes(name, data)` 与 `ZipEncoder().encodeBytes(archive)`（返回 `Uint8List`）；若解析到 4.0.9 时该命名构造缺失，退化为 `ArchiveFile(name, data.length, data)`（4.x 保留为兼容别名）。

---

## 7. 任务列表（按依赖排序，5 组）

> 分组原则：按**层次/模块**聚合，禁止单文件一任务；每组 ≥3 文件。7 个逻辑阶段（数据层→服务层→收藏夹 UI→首页/统计/报告→导出→设置主题→版本收尾）映射为 5 个可并行度最高的任务。

### T01 项目基础设施与数据层（P0）

| 项 | 内容 |
|---|---|
| **目标** | 版本号与依赖就位；常量/模型/收藏夹数据层/学习设置/时钟 Provider 全部落地；旧收藏迁移可用 |
| **涉及文件** | `pubspec.yaml`（version→3.0.1+10、archive/xml 提 direct）<br/>`lib/core/constants/app_constants.dart`、`lib/core/constants/stats_constants.dart`、`lib/core/utils/date_util.dart`、`lib/core/utils/format_util.dart`<br/>`lib/data/models/favorite_folder.dart`、`stats_models.dart`、`study_settings.dart`、`theme_settings.dart`、`sentence_model.dart`（PlaylistSource）<br/>`lib/providers/folders_provider.dart`、`study_settings_provider.dart`、`clock_provider.dart`<br/>（删除）`lib/providers/favorites_provider.dart` |
| **验收点** | ① `flutter pub get` 离线成功，`flutter analyze` 0 error；② `PlaylistSource.fromString('favorites') == PlaylistSource.folder`；③ 预置旧键 `favorite_ids="[88,12,35]"` + `favorites_sort_mode="level"` 启动 → 生成 1 个「我的收藏」，顺序按 `levelOrder` 升序，`favorites_migrated_v3=true`，旧键仍在；④ 再启动一次不重复迁移（仍 1 个夹）；⑤ 旧键为 `"{坏JSON"` → 生成 1 个空夹且不崩溃；⑥ 新建/重命名/删除/重名加 `(2)`/空名→`未命名收藏夹` 单测通过；⑦ `DateUtil` 单测：跨月/跨年 `dayDiff`、`monthGrid` 首格偏移正确 |
| **依赖** | 无 |

### T02 服务层：统计采集/聚合 + 主题 seed + Word 导出内核（P0）

| 项 | 内容 |
|---|---|
| **目标** | 统计能从播放中真实采集并落盘；聚合口径按 §6；Word 生成器能产出可被 Word/WPS 打开的 `.docx`；主题种子色可注入 |
| **涉及文件** | `lib/services/stats_store.dart`、`stats_collector.dart`、`stats_aggregator.dart`<br/>`lib/providers/stats_provider.dart`<br/>`lib/services/docx_builder.dart`、`export_service.dart`<br/>`lib/core/theme/app_theme.dart`（seed 形参）、`lib/providers/theme_provider.dart`（ThemeSettings） |
| **验收点** | ① 播 3s 暂停 → 今日 `listeningSeconds` ≈3（±1s）；② 拖动进度条 10 次 → 时长不虚增；③ 1.5x 播 10s 音频 → ≈6.7s；0.8x 播 10s → ≈12.5s；④ `loopCurrent` 完整一轮 +1、两轮 +2；⑤ 单句 <2s 切走不 +1；⑥ 累计跨暂停达阈值仍 +1（会话不重置）；⑦ 距上次落盘 ≥5s 才写盘，`paused` 立即写；⑧ 跨零点钩子单测：`addListening` 在 23:59:58 加 4s → 两日各 2s；⑨ `clearAll()` 后日 key 与句子 blob 清空、`exam_date`/`favorite_folders_v3` 保留；⑩ 生成的 `.docx` 用 WPS + Word 打开结构正常、中文不乱码；A4 页边距、标题、编号、中英分行符合 §5.4；⑪ `exportScope` 三态各生成正确内容；⑫ 空夹 → `ExportError.emptyFolder` 不产文件；⑬ 主题 seed 传入后 `primary` 变化，未传时与改造前一致 |
| **依赖** | T01 |

### T03 收藏夹体系与播放器兼容（P0）

| 项 | 内容 |
|---|---|
| **目标** | 收藏夹列表/详情/多夹归属/拖拽排序/一键重排全部可用；播放器在 `folder` 源下语义与 v2 完全一致 |
| **涉及文件** | `lib/features/favorites/favorites_page.dart`（列表页重写）、`folder_detail_page.dart`、`widgets/folder_tile.dart`、`folder_edit_dialog.dart`、`folder_delete_dialog.dart`、`export_result_dialog.dart`<br/>`lib/features/audio_detail/widgets/favorite_folder_sheet.dart`、`audio_detail_page.dart`<br/>`lib/providers/audio_player_provider.dart`、`lib/features/audio_list/widgets/sentence_list_tile.dart`、`audio_list_page.dart`<br/>`lib/routing/app_router.dart`（`/favorites/:folderId`、`/detail` 的 `folder` 参数） |
| **验收点** | ① 一句可同时属 3 个夹，星标实心 = 属 ≥1 夹；② BottomSheet 勾选即时生效，「新建收藏夹」创建后自动勾选；③ 拖拽重排松手即持久化，重启保持；④ 一键按编号/等级重排后 Toast 可撤销并恢复原顺序；⑤ `/detail/:i?source=folder&folder=<id>` 正确播放夹内第 i 句；⑥ 夹内到首/末句「上一句/下一句」无反应（不循环）；⑦ 播放中在夹内「移出当前句」→ **播放不中断**，之后 next 按新列表且越界不播；⑧ 在夹内取消前序句子收藏 → 重定位后不跳句；⑨ 删除正在播放的夹 → 回落 `default` 且不崩溃；⑩ 导出空夹提示「收藏夹为空，无法导出」；⑪ 导出成功弹窗含完整路径 + 复制 + 打开 |
| **依赖** | T01、T02（导出服务） |

### T04 首页重构 + 统计页 + 阶段报告（P0）

| 项 | 内容 |
|---|---|
| **目标** | `/quote` 变为首页（一言紧凑卡 + 倒计时 + 日历 + 概览 + 报告入口）；`/stats` 三段指标；`/report` 8 屏 |
| **涉及文件** | `lib/features/home/home_dashboard_page.dart`、`home_page.dart`（Tab 文案/图标）、`widgets/quote_card.dart`、`exam_countdown_card.dart`、`study_calendar_card.dart`、`calendar_day_sheet.dart`、`stats_overview_card.dart`、`report_entry_card.dart`<br/>`lib/features/stats/stats_page.dart`、`widgets/stats_metric_grid.dart`、`week_bar_chart.dart`、`top_sentences_section.dart`<br/>`lib/features/report/report_page.dart`、`report_data.dart`、`widgets/report_slide.dart`<br/>`lib/routing/app_router.dart`（`/quote`→首页、`/stats`、`/report`）<br/>（删除）`lib/features/quote/quote_page.dart` |
| **验收点** | ① 1080×1920 首屏不滚动可见一言卡 + 倒计时卡；② Tab1 文案「首页」、图标 `home_outlined/home`（窄屏与宽屏两处）；③ 未设考试日期 → 显示引导按钮，不显示 0 天；设 D>0/0/<0 三种文案正确；跨零点回前台 N 自动同步；④ 日历 4 档着色正确（0 / ≤10min / ≤30min / >30min），今日有描边，未来日置灰不可点，可切月/回今天；⑤ 点某日 → 当日时长/进入/句数；⑥ 8 项指标 2×4，加载中显示 `—` 不闪 0；⑦ 宽屏 ≥600 走 `MaxWidthContent` 且日历与统计并排无横向溢出；⑧ `/stats` 三段切换，第三段未设阶段时置灰 + Tooltip；⑨ 近 7 天柱状图最高条为满高；⑩ Top5 次数降序、同次数编号升序、可点播放；⑪ 报告 8 屏 + 页码指示 + 完成返回；无数据时单屏兜底；⑫ 单文件均 ≤400 行 |
| **依赖** | T01、T02 |

### T05 设置页重组 + 主题色 + 导出设置 + 版本收尾（P0）

| 项 | 内容 |
|---|---|
| **目标** | 设置页六分组；主题色三态（含自定义取色）即时生效并持久化；进入次数埋点接线；`/quote` 首页与全局主题联合调试；版本与文档收尾 |
| **涉及文件** | `lib/features/settings/settings_page.dart`（组合器）、`widgets/appearance_section.dart`、`widgets/playback_sections.dart`、`widgets/study_sections.dart`、`widgets/seed_color_picker_sheet.dart`<br/>`lib/app.dart`（`WidgetsBindingObserver` 计次 + theme/seed 注入）、`lib/main.dart`（预热 `statsCollectorProvider`）<br/>`docs/architecture-v3.0.1.md`、`docs/class-diagram-v3.0.1.mermaid`、`docs/sequence-diagram-v3.0.1*.mermaid` |
| **验收点** | ① 分组顺序：外观（含主题色）/播放模式/倍速/学习与考试/导出/统计数据/关于；② 6 预设色 + 跟随系统 + 自定义（HSV + HEX），选中带勾与名称；③ 选预设/自定义后**系统动态色失效**，亮/暗双主题同种子；④ 重启保持（`theme_seed_mode`/`theme_seed_value`）；⑤ 阶段校验「结束 ≥ 开始」，非法 `SnackBar` 且不落库；⑥ 清除统计二次确认文案与 §10 一致，确认后首页归零、收藏夹与偏好不受影响；⑦ 冷启动 +1、回前台 +1、30s 内切换不重复；⑧ 首页/日历/统计/报告在浅深色与 6 预设色下对比度可辨、无硬编码色；⑨ `flutter build apk --debug` 与 `flutter build windows --debug` 均通过；⑩ 关于页显示 `3.0.1` |
| **依赖** | T02、T03、T04 |

### 7.1 任务依赖图

```mermaid
graph TD
  T01["T01 基础设施与数据层<br/>(pubspec / 常量 / 模型 / 收藏夹 / 设置 / 时钟)"]
  T02["T02 服务层<br/>(统计采集聚合 / 主题 seed / Docx 内核)"]
  T03["T03 收藏夹体系与播放器兼容<br/>(列表·详情·BottomSheet·导出入口)"]
  T04["T04 首页 + 统计页 + 报告<br/>(/quote 重构 · /stats · /report)"]
  T05["T05 设置页 + 主题色 + 埋点接线 + 收尾"]

  T01 --> T02
  T01 --> T03
  T02 --> T03
  T01 --> T04
  T02 --> T04
  T02 --> T05
  T03 --> T05
  T04 --> T05
```

---

## 8. 共享知识（跨文件约定）

| 类别 | 约定 |
|---|---|
| **Riverpod 写法** | 一律 `Notifier` / `NotifierProvider`（对齐既有，不用 `StateNotifier`）；持久化 `_prefs ??= await SharedPreferences.getInstance()` 惰性缓存；派生用 `Provider` + `select`；`build()` 内**禁止 await**，异步加载用 `_load()` 后 `state =`；跨 Notifier 读用 `ref.read`，监听用 `ref.listen`（`Provider` 体内可用） |
| **不可变状态** | 每次变更构造新实例（`copyWith` / 新 List / 新 Set），保证 Riverpod 感知；`copyWith` 遇 `null` 语义受限时的可空字段，用显式 `bool clearX` 参数（如 `AudioPlayerState.currentFolderId`） |
| **key 命名** | `snake_case`；新增前缀固定：`favorite_` / `favorites_` / `stats_` / `exam_` / `stage_` / `export_` / `theme_seed_`；全部常量集中在 `AppConstants`，**禁止**在业务代码里写字面量 key |
| **日期** | 统一 `yyyy-MM-dd` 本地日期；用 `DateUtil.dateOnly(DateTime)` 归一；比较用 `dayDiff`（按 `DateTime(y,m,d)` 天差，不涉及时区/DST）；**不引入 intl** |
| **时间戳** | epoch **毫秒** int（`lastPlayedAt`、`createdAt`、`stats_last_launch_ms`） |
| **时长格式化** | `FormatUtil.clock(d)` → 有小时 `H:MM:SS`、无小时 `MM:SS`；指标卡用 `FormatUtil.minutes(d)` → `X 分钟`（<60s 显示 `X 分钟`，0 → `0 分钟`）；听句数统一 `N 句` |
| **口径常量** | 全部进 `StatsConstants`：`maxPositionDeltaMs=1500`、`thresholdFactor=0.5`、`minThresholdMs=2000`、`maxThresholdMs=5000`、`unknownThresholdMs=3000`、`launchDedupMs=30000`、`flushIntervalMs=5000`、`studyDayMinSeconds=10`、`restartPosMs=300`、`restartPrevMs=1000`、`wallSlewFactor=1.2`、`wallSlewExtraMs=250`；**UI 层不得出现这些数字** |
| **颜色** | 只用 `Theme.of(context).colorScheme` 派生，**禁止硬编码**。日历 4 档：L0 无填充；L1 `primary.withValues(alpha:0.18)`；L2 `0.42`；L3 `0.72`（L3 文字用 `onPrimary`）。今日描边 `primary` 1.5px；未来日 `onSurface.withValues(alpha:0.38)`。等级色沿用既有 `_getLevelColor` |
| **布局** | 所有页面 body 包 `MaxWidthContent(horizontalPadding: 0)`；断点沿用 600；首页日历与统计在 ≥600 并排（`Row` + `Expanded`），窄屏单列滚动；**不嵌套可滚动区域** |
| **文案风格** | 短句、动宾、无感叹号；时间/数量用阿拉伯数字；空态给「下一步动作」而非报错；不可撤销操作用 `AlertDialog` + 明确后果；轻提示用 `SnackBar`（≤1.2s，`floating`） |
| **错误提示** | 导出失败四分类文案：`存储空间不足，请清理后重试` / `没有写入权限，请检查系统设置` / `文件被其他程序占用，请关闭后重试` / `未知错误，可复制错误信息反馈给我们`；统计无数据不报错，显示空态引导 |
| **文件行数** | 单文件 ≤400 行；页面文件只做编排，区块落 `widgets/`；一个公开 widget 一个文件（trivial 私有小件可同类共存） |
| **调试可观测** | `StatsCollector` 与 `ExportService` 用 `debugPrint` 打关键节点（flush 秒数、文件名、errno），发布前保留（体量极小） |

---

## 9. 风险与回归点

| # | 风险 | 概率 | 影响 | 规避/回归 |
|---|---|---|---|---|
| **R1** | **播放器稳定性**：新增 `currentFolderId`/`_onFoldersChanged` 打破既有「不循环 / 取消不打断 / 位置抑制」语义 | 高 | 播放错句、滑块跳动、按钮卡住 | ① `playIndex` 只在原逻辑上**追加** `folderId` 赋值，不动 `_holdPosition/_completed` 时序；② `_onFoldersChanged` 与 `_onFavoriteListChanged` **同构**（仅换列表来源）；③ 必测回归清单：切上/下句、到边界、拖动、完成后恢复、`loopCurrent`、`pauseThenNext`、后台/灵动岛切句、切换排序模式重定位 |
| **R2** | **灵动岛桥接**：采集器订阅原生 `positionStream` 会不会与 `audio_handler` 冲突 | 中 | 胶囊进度异常 | 订阅是**只读**且独立 `StreamSubscription`，不 `pause/resume` 流、不 `dispose` player；不改 `audio_handler.dart`；回归：后台播放 + 胶囊上一句/下一句 + 进度外推 |
| **R3** | **旧收藏迁移**：迁移顺序不一致 / 重复迁移 / 脏数据崩溃 | 中 | 用户收藏丢失或顺序乱 | `favorites_migrated_v3` 幂等标志 + **仅写盘成功才置位**；迁移**不删旧键**；脏 JSON 静默回退空夹；`level` 排序依赖句子加载失败时不置标志、下次重试（A3）；回归：v2.1.0 真实数据升级 → 数量/内容/顺序逐条比对 |
| **R4** | **Windows/Android 路径差异**：@ 私有目录 vs Documents；中文文件名；`open_filex` 权限 | 高 | 导出"成功但找不到文件" | Android 用 `getApplicationDocumentsDirectory()/导出/`（私有，靠 open_filex 的 FileProvider 打开）；Windows 用 `Documents/ICAO助手/导出/`；文件名做 `\/:*?"<>|` 清洗 + 同名 `(2)`；`File('$dir/$name.docx')` 直接写，**不做 URI 编码**；写后 `exists()` 自检；回归：双端各导 1 次，WPS/Word 打开，中文与英文句均正常 |
| **R5** | **后台采集漏计**：Android 深度节流导致采样间隔 >1.5s → 该段被丢弃 | 中 | 后台时长偏少 | 严格按 PRD §6.1② 执行（Δpos ≤1.5s 才算自然推进）；just_audio 采样 ~200ms 且前台服务保活，实测风险低；`maxPositionDeltaMs` 设为可调常量便于后续放宽；回归：锁屏播 3 分钟对比前台播放 |
| **R6** | **统计写盘压力**：日 key 365 个 + 句子 blob 30KB，5s 一次 | 低 | 卡顿/耗电 | 日 key 只重写"当日"（~400B）；句子 blob 仅在计次事件后置脏；`flushIfNeeded` 用 `_lastFlushAt` 节流；`getKeys()` 只在前缀 `stats_day_` 过滤时用一次 |
| **R7** | **主题注入回归**：`themeProvider` 状态类型变更影响 2 个调用点（`app.dart`、`settings_page.dart`） | 中 | 编译失败/深色模式失效 | 一次性改完两处；默认 `seedMode = system` 保证升级后**外观与 v2 完全一致**；回归：系统/浅/深 × 动态色开/关 × 6 预设 |
| **R8** | **首页首屏高度**：一言卡 + 倒计时卡必须不滚动可见 | 中 | 不达 G1 | 一言卡 `min-height:148`、最多 4 行 `ellipsis`；倒计时卡固定紧凑（`ListTile` 级高度）；在 1080×1920 与 720×1280 各验一次 |

---

## 10. 最易出错的三处（交付工程师重点提示）

| 排序 | 易错点 | 典型错误表现 | 规避办法 |
|---|---|---|---|
| **1** | **用 `state.position` 做统计** | 拖动后时长不增、`loopCurrent` 第二轮不 +1、完成后计时冻结 —— 因为 `_holdPosition/_isDragging/_completed` 把 UI 侧 position 流抑制了 | 采集器**只**订阅 `notifier.player.positionStream`（原生流）+ `processingStateStream`；`AudioPlayerState` 仅用来读 `currentSentence/isPlaying/duration`；`isPlaying` 用状态值而**不要**用 `player.playing`（后者在 completed 时会瞬时为 true） |
| **2** | **收藏夹索引错位** | 从夹 A 进播放页后切到夹 B，`currentIndex` 仍是 A 的位置 → 播错句 / 上一句跳到别夹 / 越界不播变成"卡住" | 索引永远与 `(playlistSource, currentFolderId)` 绑定：`playIndex` 必须**先**切 source+folderId **再**取列表；`/detail` 必须带 `folder=<id>`；任何夹内容变化（加/移/排序/删夹）都要 `_onFoldersChanged` 用 `blueBookOrder` 重锚；夹被删回落到 `'default'` |
| **3** | **OOXML 缺 part / 命名空间/转义错误** | Word/WPS 报「内容有问题，是否修复」、中文变方框、句子里 `&`/`<` 导致文件损坏 | 四个 part 一个不能少：`[Content_Types].xml`、`_rels/.rels`、`word/document.xml`、`word/_rels/document.xml.rels`；`document.xml` 必须带 `xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"`；`XmlBuilder` 生成（自动转义）+ `xml:space="preserve"`（中英分行缩进）；`ZipEncoder().encodeBytes()` 直接写 `Uint8List`；写完 `File.exists()` 自检后再弹窗 |

---

## 11. 附：最小 OOXML 结构（可直接照写）

```text
[Content_Types].xml
  <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml"  ContentType="application/xml"/>
    <Override PartName="/word/document.xml"
      ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  </Types>

_rels/.rels
  <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1"
      Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"
      Target="word/document.xml"/>
  </Relationships>

word/_rels/document.xml.rels
  <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>

word/document.xml（段落模板，单位 twip / half-point）
  <w:p>
    <w:pPr><w:spacing w:after="160"/></w:pPr>
    <w:r><w:rPr><w:rFonts w:ascii="Times New Roman" w:eastAsia="宋体"/><w:sz w:val="22"/></w:rPr>
      <w:t xml:space="preserve">1. Stand by.</w:t></w:r>
    <w:r><w:br/></w:r>
    <w:r><w:rPr><w:rFonts w:ascii="宋体" w:eastAsia="宋体"/><w:sz w:val="22"/></w:rPr>
      <w:t xml:space="preserve">　　等待。</w:t></w:r>
  </w:p>
  标题：<w:rPr><w:b/><w:sz w:val="36"/></w:rPr>（18pt，居中 jc=center）
  副标题：<w:sz w:val="18"/>（9pt）
  sectPr：<w:pgSz w:w="11906" w:h="16838"/>
          <w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134"
                   w:header="851" w:footer="992" w:gutter="0"/>
```

**不引入 `word/styles.xml`**：全部格式用内联 `rPr/pPr` 表达，Word/WPS 均正常渲染，part 数最少、出错面最小。

---

## 偏差记录

### D-01 `lib/providers/audio_player_provider.dart` 行数超出「单文件 ≤ 400 行」

- **现状**：617 行（本文件在 v2 起持续累积）。
- **处理**：主理人已**豁免**，本次不拆分。
- **理由**：灵动岛进度平滑外推、前台进度条、拖动/位置锁定的历史修复全部集中在该状态机内；
  拆文件需要跨文件共享 `_holdPosition / _isDragging / _completed` 三个抑制标志与
  `player.positionStream` 的订阅时序，回归风险（尤其是「拖动后时长不增」「loopCurrent
  第二轮不计」这两类已修复缺陷）大于收益。
- **结论**：列为**技术债**。后续若需拆分，必须先补齐位置锁定 / 拖动 / 完成态三条路径的
  行为级测试作为安全网，再按「状态机内核 / 播放控制 / 收藏源索引」三段切分。
