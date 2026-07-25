# 阿思ICAO助手

> 民航 ICAO 英语听力跟读练习工具 —— 支持 Android / Windows / iOS 三端。

阿思ICAO助手是一款面向民航飞行员、管制员及航空英语学习者的 ICAO 英语听力练习软件。核心功能是播放 ICAO 英文句子录音，配合原文 / 译文对照进行跟读训练，并支持多种排序与续播定位，帮助你把"听得到、听得清、说得准"练成肌肉记忆。

---

## ✨ 功能特性

- **一言**：每日一句 ICAO 英语名言 / 知识点，进入首页即可看到。
- **听音频**：内置 711 条 ICAO 英文句子录音（Opus 格式）。
  - 两种排序模式：**小蓝本顺序** 与 **按等级排序**，各自独立记忆滚动位置。
  - 每次进入自动定位到**上次播放的位置**。
  - 点开任意句子进入详情页，可查看**英文原文 + 中文翻译**对照并播放。
- **设置**：
  - 历史公告（服务端推送的更新记录与公告）
  - 关注和支持开发者
  - 意见反馈（可提交反馈给开发者）
  - 用户协议及免责声明
- **跨平台**：同一套 Flutter 代码，一次编写，Android / Windows / iOS 三端运行。

---

## 📦 支持平台与安装使用

### Android

1. 下载发布附件中的 `阿思ICAO助手_v1.1.0.apk`。
2. 在手机上允许"未知来源应用"安装，点击安装即可。
3. 首次启动会请求网络权限（用于拉取公告、一言、反馈等服务端数据）。

### Windows

1. 下载发布附件中的 `阿思ICAO助手_v1.1.0_windows.zip`。
2. **整包解压**到任意目录（不要只拎出 `.exe`，`flutter_windows.dll` / `libmpv-2.dll` / `data/` 等依赖必须一起）。
3. 双击 `icao_assistant.exe` 运行，窗口标题显示「阿思ICAO助手」。

> 说明：Windows 版音频后端基于 `just_audio_media_kit`（libmpv），已支持 Opus 播放。

### iOS

- iOS 版本通过 Codemagic 云端构建（无需本地 Mac），配置详见 `docs/ios-codemagic-guide.md`。
- 构建产物为 `.ipa`，可通过 TestFlight 或企业分发安装。

---

## 🛠 从源码构建

环境要求：**Flutter 3.44.4+** / **Dart 3.12.2+**

```bash
# 拉取代码
git clone <本仓库地址>
cd pa

# 安装依赖
flutter pub get

# Android
flutter build apk --release           # 产物: build/app/outputs/flutter-apk/app-release.apk

# Windows（需安装 Visual Studio + CMake，勾选"使用 C++ 的桌面开发"）
flutter build windows --release        # 产物: build/windows/x64/runner/Release/

# iOS（需 macOS + Xcode，或用 Codemagic 云端构建）
flutter build ios --release
```

> 服务端：应用依赖一个 FastAPI + SQLAlchemy + SQLite 的后端服务（公告、一言、反馈接口）。部署与接口说明见服务端目录，本文档不展开。

---

## 🧱 技术栈

| 层 | 技术 |
|---|---|
| UI 框架 | Flutter 3.44.4 / Dart 3.12.2 |
| 状态管理 | Riverpod |
| 路由 | GoRouter |
| 音频播放 | `just_audio`（Android / iOS）+ `just_audio_media_kit`（Windows，libmpv 后端） |
| 本地存储 | `shared_preferences` |
| 后端 | FastAPI + SQLAlchemy + SQLite |

---

## 📁 项目结构（简要）

```
pa/
├── lib/                  # Flutter 应用源码（跨平台共享）
│   ├── features/         # 各功能模块（home / audio_list / audio_detail / quote / settings / feedback / terms / update ...）
│   ├── providers/        # 状态管理（Riverpod）
│   ├── services/         # 网络 / 音频 / 更新等服务
│   ├── core/            # 常量、主题、路由
│   └── main.dart        # 入口
├── android/             # Android 平台工程
├── ios/                 # iOS 平台工程
├── windows/             # Windows 平台工程（含 Runner.rc 版本信息、安装脚本 installer/）
├── docs/                # 文档（如 iOS Codemagic 指南）
└── codemagic.yaml       # iOS 云端构建配置
```

---

## ⚠️ 免责声明

1. **学习用途**：本软件仅用于 ICAO 英语听力练习与个人学习辅助，**不替代**任何官方培训、教材或资质认证。
2. **版权声明**：软件内聚合展示的音频内容、英文句子及中文翻译，其版权归原作者或相关权利方所有；本软件仅以学习目的进行整合展示，若涉及侵权请联系开发者处理。
3. **责任限制**：开发者不对因使用或无法使用本软件所产生的任何直接、间接、附带或后果性损失承担责任。
4. **"按原样"提供**：本软件按"现状"提供，不保证其适用于任何特定目的，亦不保证服务不间断、无错误或永久可用。服务端可能因维护而暂时不可用。
5. **数据使用**：用户通过"意见反馈"提交的内容仅用于产品改进，开发者不会将其用于其他用途。
6. **平台差异**：不同操作系统（Android / Windows / iOS）在音频解码、界面布局上可能存在细微差异，属正常现象。

如使用本软件，即表示你已阅读、理解并同意上述声明。

---

## 👤 开发者

**阿思也会飞**

- 微信公众号：阿思也会飞
- 意见反馈：应用内「设置 → 意见反馈」
- 项目仓库：本 GitHub 仓库

---

## 📄 开源协议

本仓库当前用于个人项目展示与分发。如需基于本代码进行二次开发或商用，请先与开发者联系并取得授权。

---

*版本：v1.1.0 · 最后更新：2026-07-25*
