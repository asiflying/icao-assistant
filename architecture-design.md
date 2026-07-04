# 阿思ICAO助手 - 系统架构设计文档

> **项目名称**：阿思ICAO助手  
> **技术栈**：Flutter 3.44.4 + Dart 3.12.2  
> **目标平台**：原生 Android  
> **包名**：`com.asi.icao.assistant`  
> **架构师**：高见远（Gao）

---

## Part A: System Design

### 1. Implementation Approach

#### 1.1 核心技术挑战

| 挑战 | 说明 | 解决方案 |
|------|------|----------|
| 大列表渲染 | 721条数据的播放列表 | 使用 `ListView.builder` 懒加载，仅渲染可见项 |
| 音频播放状态管理 | 播放/暂停/上一句/下一句 + 三种播放模式 + 四种倍速 | Riverpod StateNotifier 统一管理，监听 ExoPlayer 完成事件 |
| 底部导航栏可见性控制 | 一级界面显示，二级界面隐藏 | GoRouter `StatefulShellRoute` + 独立路由方案 |
| 主题切换与持久化 | 深色/浅色/跟随系统，重启后保持 | SharedPreferences 持久化 + Riverpod 全局状态 |
| ExoPlayer + Opus 解码 | 底层必须使用 ExoPlayer 播放 .opus 文件 | `just_audio` 包在 Android 底层自动使用 ExoPlayer (Media3)，原生支持 Opus 编解码 |
| 音频文件映射 | Excel 第1列值 N → NNN.opus (3位补零) | `AudioPathUtil` 工具类统一处理路径映射 |
| 数据预处理 | Excel → JSON，筛选721条有效数据 | Python 预处理脚本，生成 JSON + 拷贝 .opus 文件到 assets |

#### 1.2 框架与库选型

**状态管理：Riverpod (`flutter_riverpod`)**

选择 Riverpod 而非 Provider 的理由：
1. **编译安全**：Provider 在编译时解析，避免运行时 `ProviderNotFoundException`
2. **无需 BuildContext**：音频播放器状态可在多处读取，不依赖 Widget 树
3. **自动资源释放**：Riverpod 的 `autoDispose` 修饰符自动管理 AudioPlayer 生命周期
4. **状态可测试**：override 机制使单元测试更简单
5. **更适合复杂状态**：音频播放涉及播放状态、进度流、完成事件等异步状态，Riverpod 的 `Notifier` + `Stream` 模式处理更优雅

**路由：GoRouter (`go_router`)**

- 使用 `StatefulShellRoute.indexedStack` 实现底部导航栏的 tab 切换（保持各 tab 页面状态）
- 二级界面（播放详情）作为独立路由，自动隐藏底部导航栏
- 类型安全的路由参数传递

**音频播放：`just_audio`**

- Android 底层自动使用 ExoPlayer (Media3)，满足 PRD 要求
- ExoPlayer 原生支持 Opus 编解码器，无需额外配置
- 提供 `positionStream`、`playerStateStream`、`processingStateStream` 等流式 API
- 支持 `setSpeed()` 倍速播放

**数据持久化：`shared_preferences`**

- 存储主题模式、播放模式、播放倍速
- 轻量级键值对存储，适合简单设置项

#### 1.3 架构模式

采用 **Feature-First 目录结构 + Riverpod 状态管理 + Repository 数据访问模式**：

```
UI Layer (Widgets/Pages)
    ↓ watch/read
State Layer (Riverpod Notifiers)
    ↓ call
Data Layer (Repository)
    ↓ read
Assets (JSON + Opus files)
```

- **Feature-First**：按功能模块组织代码（`features/audio_list/`、`features/audio_detail/` 等）
- **Repository 模式**：数据加载逻辑封装在 Repository 中，UI 不直接接触数据源
- **单向数据流**：UI → Notifier → State → UI，状态变更可预测

---

### 2. File List

```
E:\ICAO Helper\pa\
├── pubspec.yaml                              # 项目依赖与 assets 声明
├── analysis_options.yaml                     # Dart 代码分析规则
├── architecture-design.md                    # 本架构设计文档
├── docs/
│   ├── class-diagram.mermaid                 # 类图（单独文件）
│   └── sequence-diagram.mermaid              # 时序图（单独文件）
├── scripts/
│   └── preprocess_data.py                    # 数据预处理脚本（Excel→JSON + 拷贝opus）
├── assets/
│   ├── data/
│   │   └── sentences.json                    # 预处理后的721条句子数据
│   └── audio/                                # 721个 .opus 音频文件
│       ├── 001.opus
│       ├── 002.opus
│       └── ... (共721个文件)
└── lib/
    ├── main.dart                             # 应用入口，ProviderScope 初始化
    ├── app.dart                              # MaterialApp 配置，主题与路由绑定
    ├── core/
    │   ├── constants/
    │   │   └── app_constants.dart            # 全局常量（路径、可用倍速列表等）
    │   ├── theme/
    │   │   └── app_theme.dart                # Material 3 主题配置（light/dark）
    │   └── utils/
    │       └── audio_path_util.dart          # 音频路径映射工具 (N → NNN.opus)
    ├── data/
    │   ├── models/
    │   │   └── sentence_model.dart           # Sentence 数据模型 + 枚举定义
    │   └── repositories/
    │       └── sentence_repository.dart      # 从 assets JSON 加载句子数据
    ├── providers/
    │   ├── theme_provider.dart               # 主题模式状态管理（system/light/dark）
    │   ├── settings_provider.dart            # 播放模式 + 倍速设置状态管理
    │   ├── sentence_list_provider.dart       # 句子列表数据 + 排序模式状态管理
    │   └── audio_player_provider.dart        # 音频播放器核心状态管理
    ├── routing/
    │   └── app_router.dart                   # GoRouter 路由配置
    ├── features/
    │   ├── home/
    │   │   └── home_page.dart                # 主框架：底部导航栏 + IndexedStack
    │   ├── quote/
    │   │   └── quote_page.dart               # 一言页面（占位："功能开发中"）
    │   ├── audio_list/
    │   │   ├── audio_list_page.dart          # 一级界面：播放列表
    │   │   └── widgets/
    │   │       └── sentence_list_tile.dart   # 列表项组件
    │   ├── audio_detail/
    │   │   ├── audio_detail_page.dart        # 二级界面：播放详情
    │   │   └── widgets/
    │   │       ├── playback_controls.dart    # 底部播放控制区（上一句/播放暂停/下一句）
    │   │       └── text_display_panel.dart   # 文本展示面板（英文/中文）
    │   └── settings/
    │       └── settings_page.dart            # 设置页面（主题/播放模式/倍速）
    └── widgets/
        └── shared/
            └── empty_state_widget.dart       # 通用空状态占位组件
```

**文件统计**：共 20 个 `.dart` 源文件 + 1 个 Python 脚本 + 1 个 JSON 数据文件 + 721 个音频文件

---

### 3. Data Structures and Interfaces

#### 3.1 类图

```mermaid
classDiagram
    class Sentence {
        +int blueBookOrder
        +int levelOrder
        +int level
        +String englishText
        +String chineseText
        +String audioAssetPath
        +fromJson(Map~String,dynamic~ json) Sentence
        +levelLabel String
    }

    class SortMode {
        <<enumeration>>
        blueBook
        level
        +label String
    }

    class PlayMode {
        <<enumeration>>
        autoNext
        loopCurrent
        pauseAfter
        +label String
    }

    class ThemeModePreference {
        <<enumeration>>
        system
        light
        dark
        +toThemeMode() ThemeMode
    }

    class SentenceRepository {
        +loadSentences() Future~List~Sentence~~
        -_parseJson(String jsonStr) List~Sentence~
    }

    class AudioPathUtil {
        +getAudioPath(int blueBookOrder) String
    }

    class SentenceListState {
        +List~Sentence~ sentences
        +SortMode sortMode
        +List~Sentence~ sortedSentences
        +bool isLoading
        +String? errorMessage
    }

    class SentenceListNotifier {
        -SentenceRepository _repository
        +loadData() Future~void~
        +setSortMode(SortMode mode) void
        -_sortSentences() List~Sentence~
    }

    class AudioPlayerState {
        +int? currentIndex
        +bool isPlaying
        +Duration position
        +Duration duration
        +Sentence? currentSentence
        +bool isLoading
    }

    class AudioPlayerNotifier {
        -AudioPlayer _player
        -List~Sentence~ _sortedSentences
        -int Function() _getCurrentSortIndex
        +playIndex(int index) Future~void~
        +togglePlayPause() Future~void~
        +playNext() Future~void~
        +playPrevious() Future~void~
        +seekTo(Duration position) Future~void~
        -_onAudioComplete() void
        -_applySpeed(double speed) void
        -_loadAsset(String path) Future~void~
    }

    class SettingsState {
        +PlayMode playMode
        +double speed
    }

    class SettingsNotifier {
        +setPlayMode(PlayMode mode) Future~void~
        +setSpeed(double speed) Future~void~
        -_loadSettings() Future~void~
        -_saveSettings() Future~void~
    }

    class ThemeNotifier {
        +ThemeModePreference mode
        +setMode(ThemeModePreference mode) Future~void~
        -_loadMode() Future~void~
        -_saveMode() Future~void~
    }

    class AppRouter {
        +GoRouter config
        -_buildRoutes() List~RouteBase~
    }

    class AppTheme {
        +ThemeData lightTheme
        +ThemeData darkTheme
    }

    class AppConstants {
        +String sentencesJsonPath
        +String audioAssetsDir
        +List~double~ availableSpeeds
    }

    class HomePage {
        +StatefulNavigationShell navigationShell
        -_onTabTapped(int index) void
    }

    class AudioListPage {
        +build(BuildContext context) Widget
        -_buildSortSelector() Widget
        -_buildSentenceList() Widget
    }

    class AudioDetailPage {
        +int index
        +build(BuildContext context) Widget
        -_buildEnglishPanel() Widget
        -_buildChinesePanel() Widget
        -_buildControls() Widget
    }

    class SettingsPage {
        +build(BuildContext context) Widget
        -_buildThemeSection() Widget
        -_buildPlayModeSection() Widget
        -_buildSpeedSection() Widget
    }

    class QuotePage {
        +build(BuildContext context) Widget
    }

    %% Relationships
    SentenceRepository --> Sentence : creates
    SentenceListNotifier --> SentenceListState : manages
    SentenceListState --> Sentence : contains
    SentenceListState --> SortMode : uses
    SentenceListNotifier --> SentenceRepository : uses
    AudioPlayerNotifier --> AudioPlayerState : manages
    AudioPlayerState --> Sentence : references
    AudioPlayerNotifier ..> AudioPathUtil : uses
    AudioPlayerNotifier ..> SettingsNotifier : watches
    SettingsNotifier --> SettingsState : manages
    SettingsState --> PlayMode : uses
    ThemeNotifier --> ThemeModePreference : manages
    AudioListPage --> SentenceListNotifier : watches
    AudioListPage --> AudioPlayerNotifier : uses
    AudioDetailPage --> AudioPlayerNotifier : watches
    AudioDetailPage --> SettingsNotifier : watches
    SettingsPage --> ThemeNotifier : watches
    SettingsPage --> SettingsNotifier : watches
    HomePage --> AppRouter : uses
```

#### 3.2 核心数据结构详解

**Sentence 模型**：
```dart
class Sentence {
  final int blueBookOrder;    // Excel A列：小蓝本顺序（1~900）
  final int levelOrder;       // Excel B列：等级顺序（1~721）
  final int level;            // Excel C列：等级（2/3/4）
  final String englishText;   // Excel D列：英文原文
  final String chineseText;   // Excel E列：中文释义

  // 计算属性
  String get audioAssetPath => 'assets/audio/${blueBookOrder.toString().padLeft(3, '0')}.opus';
  String get levelLabel => '等级$level';  // "等级2" / "等级3" / "等级4"
}
```

**AudioPlayerState 状态**：
```dart
class AudioPlayerState {
  final int? currentIndex;        // 当前播放在排序列表中的索引
  final bool isPlaying;           // 是否正在播放
  final Duration position;        // 当前播放进度
  final Duration duration;        // 音频总时长
  final Sentence? currentSentence; // 当前播放的句子
  final bool isLoading;           // 是否正在加载音频
}
```

**SettingsState 状态**：
```dart
class SettingsState {
  final PlayMode playMode;  // 播放模式
  final double speed;       // 播放倍速（0.8/1.0/1.2/1.5）
}
```

---

### 4. Program Call Flow

#### 4.1 应用初始化流程

```mermaid
sequenceDiagram
    participant User
    participant main.dart
    participant ProviderScope
    participant ThemeNotifier
    participant SettingsNotifier
    participant SentenceListNotifier
    participant SentenceRepository

    User->>main.dart: 启动应用
    main.dart->>ProviderScope: 初始化 ProviderScope
    main.dart->>ThemeNotifier: 触发 build()
    ThemeNotifier->>ThemeNotifier: 从 SharedPreferences 读取 themeMode
    ThemeNotifier-->>ThemeNotifier: 默认 system 模式
    main.dart->>SettingsNotifier: 触发 build()
    SettingsNotifier->>SettingsNotifier: 从 SharedPreferences 读取 playMode + speed
    SettingsNotifier-->>SettingsNotifier: 默认 autoNext + 1.0x
    main.dart->>SentenceListNotifier: 触发 build()
    SentenceListNotifier->>SentenceListNotifier: loadData()
    SentenceListNotifier->>SentenceRepository: loadSentences()
    SentenceRepository->>SentenceRepository: rootBundle.loadString('assets/data/sentences.json')
    SentenceRepository->>SentenceRepository: json.decode + 解析为 List<Sentence>
    SentenceRepository-->>SentenceListNotifier: 721 条 Sentence 对象
    SentenceListNotifier->>SentenceListNotifier: 按 blueBookOrder 排序（默认）
    main.dart->>main.dart: 构建 MaterialApp，绑定 theme + router
    main.dart-->>User: 显示听音频列表界面
```

#### 4.2 播放列表加载与排序切换

```mermaid
sequenceDiagram
    participant User
    participant AudioListPage
    participant SentenceListNotifier
    participant SentenceRepository

    User->>AudioListPage: 切换到"听音频"Tab
    AudioListPage->>SentenceListNotifier: ref.watch(sentenceListProvider)
    Note over SentenceListNotifier: 如果数据已加载，直接返回缓存
    SentenceListNotifier-->>AudioListPage: SentenceListState(sentences, sortMode=blueBook, isLoading=false)
    AudioListPage->>AudioListPage: 渲染排序选择器 + ListView.builder
    
    Note over AudioListPage: ListView.builder 懒加载，仅渲染可见项
    AudioListPage-->>User: 显示721条句子列表（按小蓝本顺序）

    User->>AudioListPage: 点击"按等级排序"
    AudioListPage->>SentenceListNotifier: ref.read().setSortMode(SortMode.level)
    SentenceListNotifier->>SentenceListNotifier: 按 levelOrder 升序重新排序
    SentenceListNotifier-->>AudioListPage: SentenceListState(sortMode=level, sortedSentences=[...])
    AudioListPage-->>User: 列表重新渲染（按等级顺序）
```

#### 4.3 音频播放流程（进入详情页 → 播放 → 暂停）

```mermaid
sequenceDiagram
    participant User
    participant AudioListPage
    participant AppRouter
    participant AudioDetailPage
    participant AudioPlayerNotifier
    participant SettingsNotifier
    participant AudioPlayer

    User->>AudioListPage: 点击列表中某个句子
    AudioListPage->>AppRouter: context.go('/detail/$index')
    AppRouter->>AudioDetailPage: 构建 AudioDetailPage(index: index)
    Note over AppRouter: detail 路由在 ShellRoute 之外，底部导航栏自动隐藏

    User->>AudioDetailPage: 点击播放按钮
    AudioDetailPage->>AudioPlayerNotifier: ref.read().playIndex(index)
    
    AudioPlayerNotifier->>SettingsNotifier: ref.watch(settingsProvider).speed
    SettingsNotifier-->>AudioPlayerNotifier: speed = 1.0
    
    AudioPlayerNotifier->>AudioPlayerNotifier: 获取 sortedSentences[index]
    AudioPlayerNotifier->>AudioPlayerNotifier: 获取 sentence.audioAssetPath
    AudioPlayerNotifier->>AudioPlayer: setAsset('assets/audio/001.opus')
    AudioPlayerNotifier->>AudioPlayer: setSpeed(1.0)
    AudioPlayerNotifier->>AudioPlayer: play()
    
    AudioPlayer-->>AudioPlayerNotifier: positionStream 发送进度更新
    AudioPlayerNotifier-->>AudioDetailPage: AudioPlayerState(isPlaying=true, currentSentence=...)
    AudioDetailPage-->>User: 显示暂停图标 + 英文/中文文本 + 进度

    User->>AudioDetailPage: 点击暂停按钮
    AudioDetailPage->>AudioPlayerNotifier: ref.read().togglePlayPause()
    AudioPlayerNotifier->>AudioPlayer: pause()
    AudioPlayerNotifier-->>AudioDetailPage: AudioPlayerState(isPlaying=false)
    AudioDetailPage-->>User: 显示播放图标
```

#### 4.4 上一句/下一句导航

```mermaid
sequenceDiagram
    participant User
    participant AudioDetailPage
    participant AudioPlayerNotifier
    participant SentenceListNotifier
    participant AudioPlayer

    User->>AudioDetailPage: 点击"下一句"
    AudioDetailPage->>AudioPlayerNotifier: ref.read().playNext()
    
    AudioPlayerNotifier->>SentenceListNotifier: 获取当前排序列表
    SentenceListNotifier-->>AudioPlayerNotifier: sortedSentences (721条)
    
    AudioPlayerNotifier->>AudioPlayerNotifier: nextIndex = currentIndex + 1
    alt nextIndex < sortedSentences.length
        AudioPlayerNotifier->>AudioPlayerNotifier: 获取 sortedSentences[nextIndex]
        AudioPlayerNotifier->>AudioPlayer: setAsset(nextSentence.audioAssetPath)
        AudioPlayerNotifier->>AudioPlayer: play()
        AudioPlayerNotifier-->>AudioDetailPage: AudioPlayerState(currentIndex=nextIndex, currentSentence=nextSentence)
        AudioDetailPage-->>User: 更新英文/中文文本 + 播放状态
    else nextIndex >= length (已到最后一句)
        AudioPlayerNotifier->>AudioPlayerNotifier: 保持当前状态不变
        AudioPlayerNotifier-->>AudioDetailPage: 状态不变
    end

    User->>AudioDetailPage: 点击"上一句"
    AudioDetailPage->>AudioPlayerNotifier: ref.read().playPrevious()
    AudioPlayerNotifier->>AudioPlayerNotifier: prevIndex = currentIndex - 1
    alt prevIndex >= 0
        AudioPlayerNotifier->>AudioPlayer: setAsset(prevSentence.audioAssetPath)
        AudioPlayerNotifier->>AudioPlayer: play()
        AudioPlayerNotifier-->>AudioDetailPage: AudioPlayerState(currentIndex=prevIndex)
    else prevIndex < 0 (已是第一句)
        AudioPlayerNotifier->>AudioPlayerNotifier: 保持当前状态不变
    end
```

#### 4.5 音频播放完成 → 播放模式处理

```mermaid
sequenceDiagram
    participant AudioPlayer
    participant AudioPlayerNotifier
    participant SettingsNotifier
    participant AudioDetailPage

    AudioPlayer->>AudioPlayerNotifier: processingStateStream 发送 completed
    AudioPlayerNotifier->>SettingsNotifier: ref.read(settingsProvider).playMode
    SettingsNotifier-->>AudioPlayerNotifier: playMode

    alt playMode == autoNext (自动播放下一句)
        AudioPlayerNotifier->>AudioPlayerNotifier: playNext()
        AudioPlayerNotifier->>AudioPlayer: setAsset(nextAudioPath)
        AudioPlayerNotifier->>AudioPlayer: play()
        AudioPlayerNotifier-->>AudioDetailPage: 更新 currentSentence + isPlaying=true
    else playMode == loopCurrent (连续循环播放)
        AudioPlayerNotifier->>AudioPlayer: seek(Duration.zero)
        AudioPlayerNotifier->>AudioPlayer: play()
        Note over AudioPlayer: 从头重新播放当前音频
    else playMode == pauseAfter (播放完自动暂停)
        AudioPlayerNotifier->>AudioPlayer: stop()
        AudioPlayerNotifier->>AudioPlayerNotifier: state = isPlaying(false)
        AudioPlayerNotifier-->>AudioDetailPage: 显示播放按钮（已暂停）
    end
```

#### 4.6 设置变更 → 影响播放器

```mermaid
sequenceDiagram
    participant User
    participant SettingsPage
    participant SettingsNotifier
    participant SharedPreferences
    participant AudioPlayerNotifier
    participant AudioPlayer
    participant ThemeNotifier

    User->>SettingsPage: 选择倍速 1.5x
    SettingsPage->>SettingsNotifier: ref.read().setSpeed(1.5)
    SettingsNotifier->>SharedPreferences: 保存 speed=1.5
    SettingsNotifier-->>SettingsNotifier: state = SettingsState(speed=1.5)
    
    Note over AudioPlayerNotifier: 监听 settingsProvider 变化
    AudioPlayerNotifier->>AudioPlayerNotifier: 检测到 speed 变更
    AudioPlayerNotifier->>AudioPlayer: setSpeed(1.5)
    Note over AudioPlayer: 实时生效，当前播放立即调整倍速

    User->>SettingsPage: 选择播放模式 = 连续循环
    SettingsPage->>SettingsNotifier: ref.read().setPlayMode(PlayMode.loopCurrent)
    SettingsNotifier->>SharedPreferences: 保存 playMode=loopCurrent
    SettingsNotifier-->>AudioPlayerNotifier: playMode 变更通知
    Note over AudioPlayerNotifier: 下次音频完成时将循环播放

    User->>SettingsPage: 选择主题 = 深色模式
    SettingsPage->>ThemeNotifier: ref.read().setMode(ThemeModePreference.dark)
    ThemeNotifier->>SharedPreferences: 保存 themeMode=dark
    ThemeNotifier-->>ThemeNotifier: state = ThemeModePreference.dark
    Note over app.dart: MaterialApp 监听 themeProvider，重建为 darkTheme
```

---

### 5. Anything UNCLEAR

#### 5.1 已做出的假设

| 编号 | 假设内容 | 理由 |
|------|----------|------|
| A1 | 播放详情页底部不显示播放进度条/滑块 | PRD 未提及进度条，底部操作区仅要求三个按钮 |
| A2 | 初始打开应用默认显示"听音频"Tab | 核心功能，"一言"仅占位 |
| A3 | 排序模式默认为"小蓝本顺序" | PRD 中列为第一选项 |
| A4 | 到达第一句/最后一句时，上一句/下一句按钮不循环 | 更符合直觉，避免用户困惑 |
| A5 | 播放模式默认为"自动播放下一句" | 最常用的听写练习模式 |
| A6 | 倍速默认为 1.0x | PRD 明确标注为默认值 |
| A7 | 主题模式默认为"跟随系统" | 符合 Material Design 规范 |
| A8 | 音频文件不缓存到本地文件系统，直接从 assets 播放 | 30MB 全量打包在 assets 内，无需额外缓存 |
| A9 | Material 3 种子色使用默认蓝色 | PRD 未指定品牌色 |

#### 5.2 待确认事项

| 编号 | 问题 | 影响 |
|------|------|------|
| Q1 | 播放详情页是否需要显示播放进度条？ | 影响 UI 布局和 AudioPlayerState 设计 |
| Q2 | "上一句/下一句"到达边界时是否循环到首尾？ | 影响 playNext/playPrevious 逻辑 |
| Q3 | 应用退出后再进入，是否需要记住上次播放的位置？ | 影响是否需要持久化 currentIndex |
| Q4 | 播放列表是否需要搜索/筛选功能？ | PRD 未提及，当前不设计 |
| Q5 | Excel 中英文原文末尾的 `\n` 是否需要去除？ | 影响 UI 显示，当前假设去除 |
| Q6 | 是否需要 Android 12+ 动态取色（Dynamic Color）？ | 影响 AppTheme 设计，当前未启用 |

---

## Part B: Task Decomposition

### 6. Required Packages

```
# pubspec.yaml dependencies
flutter_riverpod: ^2.5.1          # 状态管理（选择理由见 1.2 节）
go_router: ^14.2.0                # 声明式路由（StatefulShellRoute 实现 tab 导航）
just_audio: ^0.9.39               # 音频播放引擎（Android 底层使用 ExoPlayer/Media3，原生支持 Opus）
shared_preferences: ^2.3.0        # 轻量级持久化（主题/播放模式/倍速）

# dev_dependencies
flutter_lints: ^4.0.0             # Flutter 官方代码规范
```

**依赖说明**：
- `just_audio` 在 Android 平台自动引入 ExoPlayer (Media3) 作为底层播放器，无需额外 Android 原生配置
- `just_audio` 的 Opus 解码依赖 ExoPlayer 内置的 Opus Decoder，无需单独添加解码器
- 无需 `path_provider`（音频从 assets 读取，不涉及文件系统缓存）
- 无需 `http`（无网络请求）

---

### 7. Task List

#### T01: 项目基础设施

| 项目 | 内容 |
|------|------|
| **任务名** | 项目基础设施搭建（配置文件 + 入口文件 + 主题 + 路由 + 常量） |
| **源文件** | `pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`, `lib/app.dart`, `lib/core/theme/app_theme.dart`, `lib/core/constants/app_constants.dart`, `lib/routing/app_router.dart` |
| **依赖** | 无 |
| **优先级** | P0 |

**任务内容**：
1. 使用 `flutter create` 初始化项目，配置包名 `com.asi.icao.assistant`
2. 编写 `pubspec.yaml`：声明上述依赖包 + assets 目录（`assets/data/`、`assets/audio/`）
3. 编写 `main.dart`：初始化 `ProviderScope`，启动应用
4. 编写 `app.dart`：配置 `MaterialApp.router`，绑定 GoRouter 和 ThemeNotifier，启用 Material 3
5. 编写 `app_theme.dart`：定义 light/dark 主题（`ColorScheme.fromSeed`），不指定自定义字体（跟随系统字体）
6. 编写 `app_constants.dart`：定义路径常量、可用倍速列表 `[0.8, 1.0, 1.2, 1.5]`
7. 编写 `app_router.dart`：配置 `StatefulShellRoute.indexedStack`（3个分支：quote/audio/settings）+ 独立的 `/detail/:index` 路由
8. 验证：空壳应用可编译运行，底部导航栏可切换三个空白 Tab

---

#### T02: 数据层 + 状态管理基础

| 项目 | 内容 |
|------|------|
| **任务名** | 数据模型 + Repository + 全部 Provider 状态管理 |
| **源文件** | `lib/data/models/sentence_model.dart`, `lib/data/repositories/sentence_repository.dart`, `lib/core/utils/audio_path_util.dart`, `lib/providers/theme_provider.dart`, `lib/providers/settings_provider.dart`, `lib/providers/sentence_list_provider.dart`, `lib/providers/audio_player_provider.dart` |
| **依赖** | T01 |
| **优先级** | P0 |

**任务内容**：
1. 编写 `sentence_model.dart`：
   - `Sentence` 类（5个字段 + `audioAssetPath` 计算属性 + `levelLabel` 计算属性 + `fromJson` 工厂方法）
   - `SortMode` 枚举（`blueBook` / `level`，含 `label` 属性）
   - `PlayMode` 枚举（`autoNext` / `loopCurrent` / `pauseAfter`，含 `label` 属性）
   - `ThemeModePreference` 枚举（`system` / `light` / `dark`，含 `toThemeMode()` 方法）
2. 编写 `audio_path_util.dart`：`getAudioPath(int blueBookOrder)` → `assets/audio/NNN.opus`（3位补零）
3. 编写 `sentence_repository.dart`：`loadSentences()` 从 assets JSON 加载并解析为 `List<Sentence>`
4. 编写 `theme_provider.dart`：`ThemeNotifier` 管理主题模式，启动时从 SharedPreferences 加载，变更时持久化
5. 编写 `settings_provider.dart`：`SettingsNotifier` 管理播放模式 + 倍速，启动时加载，变更时持久化
6. 编写 `sentence_list_provider.dart`：`SentenceListNotifier` 管理句子列表数据 + 排序模式，`loadData()` 从 Repository 加载，`setSortMode()` 切换排序
7. 编写 `audio_player_provider.dart`：
   - `AudioPlayerState` 不可变状态类
   - `AudioPlayerNotifier` 封装 `just_audio.AudioPlayer`
   - `playIndex()` / `togglePlayPause()` / `playNext()` / `playPrevious()` / `seekTo()` 方法
   - 监听 `processingStateStream` 处理播放完成事件（根据 PlayMode 执行不同逻辑）
   - 监听 `settingsProvider` 变化，实时应用倍速
   - 监听 `sentenceListProvider` 获取当前排序列表用于上/下一句导航
8. 验证：编写临时测试页面验证数据加载和播放器基本功能

---

#### T03: 主框架 + 播放列表（一级界面）

| 项目 | 内容 |
|------|------|
| **任务名** | 底部导航主框架 + 听音频一级界面（播放列表） |
| **源文件** | `lib/features/home/home_page.dart`, `lib/features/audio_list/audio_list_page.dart`, `lib/features/audio_list/widgets/sentence_list_tile.dart` |
| **依赖** | T01, T02 |
| **优先级** | P0 |

**任务内容**：
1. 编写 `home_page.dart`：
   - 接收 `StatefulNavigationShell`，构建 `Scaffold` + `NavigationBar`（Material 3 底部导航）
   - 三个 Tab 项："一言"、"听音频"、"设置"（使用 Material 3 `NavigationBar` 组件）
   - `_onTabTapped(index)` 调用 `navigationShell.goBranch(index)`
   - Body 使用 `navigationShell` 直接渲染当前分支页面
2. 编写 `audio_list_page.dart`：
   - 使用 `ref.watch(sentenceListProvider)` 获取列表状态
   - 顶部排序选择器：`SegmentedButton` 或 `PopupMenuButton`（"小蓝本顺序" / "按等级排序"）
   - 使用 `ListView.builder` 渲染 721 条数据（懒加载）
   - 加载中显示 `CircularProgressIndicator`
   - 点击列表项 → `context.go('/detail/$index')` 跳转到二级界面
3. 编写 `sentence_list_tile.dart`：
   - `ListTile` 组件展示：英文原文（`maxLines: 2`, `overflow: TextOverflow.ellipsis`）+ 等级标签（`Chip` 或 `Badge`）
   - 等级标签样式：等级2=蓝色、等级3=橙色、等级4=红色（使用 Material 3 `ColorScheme`）
4. 验证：列表可正常加载721条数据，排序切换正常，点击可跳转

---

#### T04: 播放详情（二级界面）

| 项目 | 内容 |
|------|------|
| **任务名** | 听音频二级界面（播放详情页） |
| **源文件** | `lib/features/audio_detail/audio_detail_page.dart`, `lib/features/audio_detail/widgets/playback_controls.dart`, `lib/features/audio_detail/widgets/text_display_panel.dart` |
| **依赖** | T01, T02, T03 |
| **优先级** | P0 |

**任务内容**：
1. 编写 `text_display_panel.dart`：
   - `EnglishTextPanel`：占据屏幕上方 1/3 高度（使用 `Expanded(flex: 1)` 或 `FractionallySizedBox`）
   - 英文原文居中显示，可滚动（防超长文本），文字较大
   - `ChineseTextPanel`：中部区域，中文释义居中显示
   - 两个面板使用 `Card` 或 `Container` 包裹，带圆角和背景色
2. 编写 `playback_controls.dart`：
   - 底部操作区，使用 `Row` 均匀排列三个按钮
   - 左侧："上一句"按钮（`IconButton` + `Icons.skip_previous`）
   - 中间："播放/暂停"按钮（`IconButton.filled` 或 `FloatingActionButton`，尺寸最大，`Icons.play_arrow` / `Icons.pause`）
   - 右侧："下一句"按钮（`IconButton` + `Icons.skip_next`）
   - 通过 `ref.watch(audioPlayerProvider)` 获取 `isPlaying` 状态切换图标
   - 调用 `ref.read(audioPlayerProvider.notifier).playNext()` / `playPrevious()` / `togglePlayPause()`
3. 编写 `audio_detail_page.dart`：
   - 使用 `Column` 布局：`EnglishTextPanel`（flex: 1）+ `ChineseTextPanel`（flex: 1）+ `PlaybackControls`（固定高度）
   - 接收 `index` 参数，进入页面时自动调用 `playIndex(index)` 开始播放
   - 使用 `ref.watch(audioPlayerProvider)` 监听状态变化，更新 UI
   - `AppBar` 带返回按钮（GoRouter 自动处理）
   - 底部导航栏自然隐藏（路由在 ShellRoute 之外）
4. 验证：进入详情页自动播放，播放/暂停/上一句/下一句功能正常，播放模式生效

---

#### T05: 一言 + 设置 + 数据预处理 + 集成调试

| 项目 | 内容 |
|------|------|
| **任务名** | 一言占位页 + 设置页 + 数据预处理脚本 + 全局集成调试 |
| **源文件** | `lib/features/quote/quote_page.dart`, `lib/features/settings/settings_page.dart`, `lib/widgets/shared/empty_state_widget.dart`, `scripts/preprocess_data.py` |
| **依赖** | T01, T02 |
| **优先级** | P1 |

**任务内容**：
1. 编写 `empty_state_widget.dart`：通用空状态/占位组件（图标 + 提示文字），供一言页面使用
2. 编写 `quote_page.dart`：使用 `EmptyStateWidget` 显示"功能开发中"
3. 编写 `settings_page.dart`：
   - 主题切换：`RadioListTile` 或 `SegmentedButton`（深色/浅色/跟随系统），调用 `ThemeNotifier.setMode()`
   - 播放模式：`RadioListTile` 列表（三个选项），调用 `SettingsNotifier.setPlayMode()`
   - 音频速度：`RadioListTile` 或 `SegmentedButton`（0.8/1.0/1.2/1.5），调用 `SettingsNotifier.setSpeed()`
   - 所有设置即时生效（Riverpod 自动通知相关 Provider）
4. 编写 `preprocess_data.py`：
   - 读取 Excel 文件 `E:\ICAO Helper\docx\文件 中文 英文对照表.xlsx`
   - 使用 `openpyxl` 解析 Sheet1，跳过表头，逐行读取
   - 过滤无数据行（`blueBookOrder` 或 `englishText` 为空的行）
   - 清理文本（去除末尾 `\n` 等多余空白）
   - 生成 `sentences.json` 保存到 `assets/data/`
   - 将对应的 721 个 .opus 文件从 `E:\ICAO Helper\opus\` 拷贝到 `assets/audio/`
   - 输出处理统计信息
5. 集成调试：
   - 运行预处理脚本，生成 JSON 和音频文件
   - 全量编译运行，验证三个 Tab 切换、列表加载、详情播放、设置变更等全流程
   - 验证深色/浅色模式切换效果
   - 验证三种播放模式 + 四种倍速行为正确
6. 验证：应用全流程可用，无崩溃，所有功能符合 PRD 要求

---

### 8. Shared Knowledge

#### 8.1 命名规范

| 类型 | 规范 | 示例 |
|------|------|------|
| 文件名 | snake_case | `audio_player_provider.dart` |
| 类名 | PascalCase | `AudioPlayerNotifier` |
| 变量/方法 | camelCase | `playIndex(int index)` |
| 常量 | lowerCamelCase | `sentencesJsonPath` |
| 枚举值 | camelCase | `PlayMode.autoNext` |
| Provider | camelCase + Provider 后缀 | `audioPlayerProvider` |

#### 8.2 状态管理约定

- **所有 Provider 使用 `autoDispose` 修饰符**：确保离开页面时自动释放资源（特别是 AudioPlayer）
- **AudioPlayerNotifier 例外**：不使用 `autoDispose`，因为播放器需要在页面切换时保持状态（如从详情页返回列表页再进入时保持播放）
- **状态类为不可变**：所有 State 类使用 `final` 字段 + `copyWith` 方法
- **Provider 命名**：`<功能名>Provider`，如 `themeProvider`、`settingsProvider`、`sentenceListProvider`、`audioPlayerProvider`

#### 8.3 路由约定

- Tab 路由：`/quote`、`/audio`、`/settings`（在 ShellRoute 内，底部导航可见）
- 详情路由：`/detail/:index`（在 ShellRoute 外，底部导航隐藏）
- 导航方式：使用 `context.go()` 切换 Tab，`context.go()` 进入详情页，返回使用 AppBar 默认 back

#### 8.4 音频文件映射规则

```
Excel A列值 N → assets/audio/{N 补零至3位}.opus

示例：
  1   → assets/audio/001.opus
  10  → assets/audio/010.opus
  100 → assets/audio/100.opus
  900 → assets/audio/900.opus
```

#### 8.5 JSON 数据格式

```json
[
  {
    "blueBookOrder": 1,
    "levelOrder": 1,
    "level": 2,
    "englishText": "Maintaining FL310.",
    "chineseText": "保持高度层 310"
  }
]
```

- 文件路径：`assets/data/sentences.json`
- 编码：UTF-8
- 共 721 条记录
- 英文原文已去除末尾 `\n`

#### 8.6 主题约定

- 使用 Material 3（`useMaterial3: true`，Flutter 3.x 默认启用）
- 不指定自定义字体（`fontFamily` 不设置），全局跟随系统字体
- 种子色：默认蓝色（`Colors.blue` → `ColorScheme.fromSeed`）
- 深色/浅色主题通过 `ThemeMode` 控制，由 `ThemeNotifier` 提供状态

#### 8.7 播放模式行为定义

| PlayMode | 行为 |
|----------|------|
| `autoNext` | 当前音频播放完成后，自动播放排序列表中的下一句 |
| `loopCurrent` | 当前音频播放完成后，从头重新播放当前音频 |
| `pauseAfter` | 当前音频播放完成后，停止播放并显示播放按钮 |

#### 8.8 排序规则

| SortMode | 排序字段 | 说明 |
|----------|----------|------|
| `blueBook` | `blueBookOrder` 升序 | 小蓝本顺序，对应 Excel A列 |
| `level` | `levelOrder` 升序 | 按等级排序，对应 Excel B列 |

**重要**：上一句/下一句的导航严格基于当前选定的排序模式。

---

### 9. Task Dependency Graph

```mermaid
graph TD
    T01[T01: 项目基础设施<br/>pubspec.yaml, main.dart, app.dart,<br/>app_theme.dart, app_constants.dart,<br/>app_router.dart, analysis_options.yaml]
    T02[T02: 数据层 + 状态管理<br/>sentence_model.dart, sentence_repository.dart,<br/>audio_path_util.dart, theme_provider.dart,<br/>settings_provider.dart, sentence_list_provider.dart,<br/>audio_player_provider.dart]
    T03[T03: 主框架 + 播放列表<br/>home_page.dart, audio_list_page.dart,<br/>sentence_list_tile.dart]
    T04[T04: 播放详情<br/>audio_detail_page.dart, playback_controls.dart,<br/>text_display_panel.dart]
    T05[T05: 一言 + 设置 + 预处理 + 集成<br/>quote_page.dart, settings_page.dart,<br/>empty_state_widget.dart, preprocess_data.py]

    T01 --> T02
    T01 --> T03
    T02 --> T03
    T02 --> T04
    T02 --> T05
    T03 --> T04
    T01 --> T05

    style T01 fill:#4CAF50,color:#fff
    style T02 fill:#2196F3,color:#fff
    style T03 fill:#FF9800,color:#fff
    style T04 fill:#FF9800,color:#fff
    style T05 fill:#9C27B0,color:#fff
```

**依赖说明**：
- T01 是所有任务的基础（项目骨架）
- T02 依赖 T01（需要项目结构和依赖包）
- T03 依赖 T01 + T02（需要 Provider 和路由）
- T04 依赖 T02 + T03（需要播放器 Provider + 列表页面跳转入口）
- T05 依赖 T01 + T02（一言和设置页只需要 Provider 和基础设施），可与 T03/T04 并行开发

---

### 附录：数据预处理脚本设计

**脚本路径**：`scripts/preprocess_data.py`

**运行方式**：`python scripts/preprocess_data.py`

**功能**：
1. 读取 `E:\ICAO Helper\docx\文件 中文 英文对照表.xlsx` (Sheet1)
2. 遍历数据行（跳过表头），过滤空行
3. 清理文本（去除英文末尾 `\n`）
4. 生成 `assets/data/sentences.json`（721条记录）
5. 从 `E:\ICAO Helper\opus\` 拷贝对应的 721 个 .opus 文件到 `assets/audio/`
6. 输出统计：总行数、有效行数、跳过行数、音频文件拷贝数

**依赖**：`openpyxl`（`pip install openpyxl`）
