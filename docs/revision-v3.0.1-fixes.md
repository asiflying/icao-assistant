# v3.0.1 修订版工程记录（同日第二次构建）

> 版本号：**`3.0.1+10`（未变）**
> 日期：2026-12-14
> 范围：**只做增量修订**，不重构既有模块；播放引擎、更新检查、公告 / 反馈 / 条款、`audio_player_provider` 的稳定性逻辑一行未动。

---

## 1. 本轮六项修订

| # | 需求 | 落点 | 关键实现 |
|---|---|---|---|
| 1 | 精简播放详情页文案 | `features/audio_detail/audio_detail_page.dart`、`widgets/playback_controls.dart` | AppBar 标题只留「第 N 句」；删掉播放控制区的「系统时钟已同步（灵动岛可平滑）」整块诊断 UI 与 `clockOffsetReadyNotifier` 通知器（连同 `audio_handler.dart` 里的声明与赋值）。`_bootEpochOffset`、`_pushPlaybackState`、平滑外推、`initClockOffset` 重试循环均未改动 |
| 2 | 设置里直接导出收藏夹 | `features/settings/widgets/study_sections.dart` | 导出范围单选下方新增 `FilledButton.tonalIcon('导出收藏夹 Word')` → `SimpleDialog` 选夹（名称 + 有效句数）→ 复用 `FolderExporter.export`（内部即 `ExportService.exportFolder` + 现有 `ExportResultDialog`，含重试）。收藏夹页原入口保持可用，**未复制第二份导出实现** |
| 3 | 主题色（含真实 Bug 修复） | `data/models/theme_settings.dart`、`features/settings/widgets/appearance_section.dart`、`widgets/seed_color_picker_sheet.dart`、`core/theme/app_theme.dart` | 预设 6 → **7**（新增「纯黑」）；三个选项的 `subtitle` 全删；`SeedMode.system.label` 与 `ThemeSettings.seedLabel` 同步改为「跟随系统取色」；「自定义」行改为 `InkWell + IgnorePointer(RadioListTile)`，**已是 custom 时点击也必定弹面板**；取色面板新增 `initialMode`，取消时连来源一起还原 |
| 4 | 用户数据导出 / 导入（迁移） | `services/data_backup_service.dart`（新）、`features/settings/widgets/data_backup_section.dart`（新） | 白名单 key（排除 `terms_accepted` 与 `last_auto_check_date` / `last_manual_check_time` 等瞬态）→ JSON `{schema:1, app:"icao_assistant", version:"3.0.1", exportedAt, prefs}`，保留 String / bool / int / double / List\<String\>；写后 `exists()` 自检；导入校验 `schema/app`，逐 key 类型校验不符跳过计数，错误分 `badFile / unsupported / ioError` |
| 5 | 首次使用功能指引 | `features/onboarding/onboarding_page.dart`（新）、`app.dart`、`core/constants/app_constants.dart` | `PageView` 4 页（听音频 / 收藏夹 / 首页与统计 / 数据备份）+ 跳过 + 下一步 / 开始使用 + 页码点，纯 `colorScheme`、`MaxWidthContent`，无图片资源；`onboarding_done` 落盘后由 `app.dart` 关覆盖层。**不用版本号区分**，老用户升级同样看一次 |
| 6 | 版本 | `pubspec.yaml`、`windows/installer.iss` | 保持 `3.0.1+10` / `3.0.1`，本轮未改 |

### 需求 4 的即时生效链路

导入成功后依次调用新增的 `reloadFromPrefs()`，**不要求用户重启**：

- 收藏夹 `FoldersNotifier.reloadFromPrefs()`
- 主题 `ThemeNotifier.reloadFromPrefs()`
- 学习与考试（考试日期 / 复习阶段 / 导出范围）`StudySettingsNotifier.reloadFromPrefs()`
- 播放设置 `SettingsNotifier.reloadFromPrefs()`
- 统计 `StatsNotifier.reloadFromPrefs()` → 新增 `StatsStore.reload()`（绕开 `_isLoaded` 短路，避免旧快照与新文件残留合并）

---

## 2. 决策：`_isAchromatic()` + `DynamicSchemeVariant.fidelity`

修订 3 原本的建议是「纯黑若暗色不可用，就用 `0xFF1B1B1B` 级纯黑并在注释说明」。**实测（Flutter 3.44.4）发现两种写法都不成立**，所以偏离了原建议：

| 种子色 | 亮色 primary | 暗色 primary | 观感 |
|---|---|---|---|
| `#000000`（默认 tonalSpot） | `#8C4A60` | `#FFB1C8` | 暗红 / 粉，**不是纯黑** |
| `#1B1B1B`（原建议兜底） | `#006874` | `#82D3E0` | 青绿，同样不是纯黑 |
| `#101010` | `#006874` | `#82D3E0` | 同上 |

根因：M3 的 `tonalSpot` 用「源色色相 + 固定 chroma 36」生成 primary，而近无彩色（R≈G≈B）在 CAM16 下**没有有意义的色相**，得到的是数值噪声 → 随机跑偏。

最终做法（`core/theme/app_theme.dart`，新增约 6 行判定 + 一个私有 `_seedScheme`）：

```dart
static ColorScheme _seedScheme(Color seed, Brightness brightness) =>
    ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: _isAchromatic(seed)
          ? DynamicSchemeVariant.fidelity   // 纯黑 / 灰 / 纯白
          : DynamicSchemeVariant.tonalSpot, // 其余保持原样
    );
```

- `_isAchromatic` 判据：`R == G == B`（`toARGB32()` 取三通道），只影响无色相种子；**6 个有彩预设与用户自定义的彩色走同一条 `tonalSpot` 分支，色值指纹与改动前逐字节一致**（QA 已独立锁定 12 组）。
- 选 `fidelity` 而不是 `monochrome`：纯黑在 `fidelity` 下亮色 primary 恰为 `#000000`、暗色 `#C6C6C6`；`monochrome` 会把纯白种子的暗色 primary 推到 `#FFFFFF`、亮色压到 `#000000` 的极端跳变，而 `fidelity` 对纯白给出亮色 `#5D5F5F`，不会出现「白按钮压白底」。
- 纯黑预设的**数据本身仍是 `Color(0xFF000000)`**，没有偷偷改成灰色。

### 可读性实测（`AppTheme` 产物）

| 模式 | primary / onPrimary | onSurface / surface |
|---|---|---|
| 亮色 | `#000000` / `#FFFFFF`（≈21:1） | `#1B1B1B` / `#F9F9F9`（≈16.9:1） |
| 暗色 | `#C6C6C6` / `#303030`（≈8.4:1） | `#E2E2E2` / `#131313`（≈15.6:1） |

测试文件 `test/core/theme/pure_black_seed_test.dart` 断言：`primary != surface`、`primary` 为无彩色、两组对比度 ≥ 4.5，且「蔚蓝预设仍偏蓝」（证明中性分支未误伤有彩种子）。

---

## 3. 本轮清理（低风险）

| 项 | 说明 |
|---|---|
| 删死代码 | `clockOffsetReadyNotifier`（声明 + 赋值）与随之失效的 `package:flutter/foundation.dart` import；`audio_handler.dart` 其余逻辑未动 |
| 修存量 unused import | `lib/core/network/api_client.dart` 的 `dart:io`、`lib/services/update_service.dart` 的 `../data/models/update_info.dart`（均已确认文件内零引用） |
| 文档 | 本文件；`CHANGELOG.md` 补 `v3.0.1` 一节（v3.0.0 未单独发布，合并记录） |

清理后静态检查：**10 issues / 0 error**（全部是既有存量告警：`avoid_print`×4、`unnecessary_cast`×2、`prefer_const_*`×4）。

---

## 4. 已知遗留

1. **导入后需下次启动才生效的项**：`sort_mode`（「听音频」排序）与 `last_played_index`（上次播放指针）。数据已正确写入本机，只是对应 provider 在启动时读一次、未纳入 `reloadFromPrefs()` 链路（属瞬态偏好，无数据丢失风险）。`read_announcement_ids` 每次读盘，故实际已即时生效。
2. **`folders_provider.dart` 423 行**：超出「单文件 ≤400 行」的工程约定，与 `audio_player_provider.dart` 同类处理，**本轮豁免不拆分**（拆分风险高于收益，且本轮为增量小改）。
3. **导入期间的播放状态**：若正在播放「收藏夹」来源的列表，导入后播放器仍持有旧 playlist，切曲时才重新对齐；属极端场景，未做特殊处理。
4. **引导页是 `MaterialApp.builder` 覆盖层而非路由**：覆盖期间系统返回键会 pop 底层路由（不影响功能与数据）。
5. **`onboarding_done` 不参与用户数据备份**：属于本机状态，换机后新机再看一次引导（预期行为）。

---

## 5. 验证

- `flutter analyze --no-pub` → **10 issues / 0 error**（清理前 12，本轮删掉 2 条 `unused_import`）
- `flutter test` → **257 passed**
- 新增测试覆盖：备份往返与 `terms_accepted` 不写入、坏 JSON / 错误 app / 错误 schema 拒绝、类型不符跳过计数、纯黑主题对比度与无彩色断言、已是 custom 时点击仍弹面板、预设色取消后不降级、导出收藏夹按钮（无夹 / 有夹 / 全失效 / 混合空夹）、引导页 4 页与落盘。
