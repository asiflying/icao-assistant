import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'services/audio_handler.dart';
import 'providers/audio_player_provider.dart';
import 'providers/stats_provider.dart';

/// 应用入口
///
/// 初始化 Provider 容器并启动应用；同时初始化 audio_service 的媒体会话，
/// 使切后台播放时能在 OPPO 流体云 / VIVO 原子通知 / 小米超级岛 / 华为实况窗
/// 上以“灵动岛”胶囊展示播放控制。
Future<void> main() async {
  // 必须在 WidgetsFlutterBinding 之前初始化 media_kit 后端，
  // 否则 Windows 上 just_audio 找不到平台实现。
  if (Platform.isWindows) {
    JustAudioMediaKit.ensureInitialized();
  }
  // 确保 Flutter 绑定初始化完成（用于 SharedPreferences 等异步初始化）
  WidgetsFlutterBinding.ensureInitialized();

  // 手动创建容器，确保 AudioService 与 UI 共用同一个 Riverpod 容器，
  // 避免出现两个播放器实例（双容器陷阱）。
  final container = ProviderContainer();

  // 预热播放器状态机，使其创建共享的 AudioPlayer 实例。
  final notifier = container.read(audioPlayerProvider.notifier);

  // 预热学习统计：读取本地统计 + 挂载采集器（只读订阅原生 positionStream），
  // 保证「播放一开始」就具备计时/计次能力，不依赖任何页面是否已打开。
  container.read(statsCollectorProvider);

  // 初始化系统媒体会话（前台通知 / 灵动岛胶囊），并保存到全局供状态机访问。
  final handler = await AudioService.init(
    builder: () => AudioPlayerHandler(notifier.player),
    config: AudioServiceConfig(
      androidNotificationChannelId: 'com.asi.icao.icao_assistant.audio',
      androidNotificationChannelName: '阿思ICAO助手 播放',
      androidNotificationIcon: 'drawable/notification_icon',
      // 暂停时保持前台，避免 Android 12+ 后台重启前台服务被拒
      // （ForegroundServiceStartNotAllowedException）。
      androidStopForegroundOnPause: false,
    ),
  );
  audioPlayerHandler = handler;

  // 提取软件 logo 到临时文件，供灵动岛胶囊左侧图标使用。
  // audio_service 在 Android 上非 content:// 的 artUri 会被当作文件路径解码，
  // 因此必须把 assets 内的 png 取出为真实文件再传入 Uri.file(...)。
  await _prepareLogoArt();

  // 测算墙钟与 SystemClock.elapsedRealtime 的偏移量，供灵动岛进度条平滑外推
  // （见 audio_handler.dart 中 _bootEpochOffset 的注释）。
  // 后台持续重试，不阻塞启动；offset 就绪后会主动推一次 PlaybackState 自愈。
  unawaited(initClockOffset());

  // 将胶囊上的“上一句 / 下一句”按钮转发到播放器。
  audioPlayerHandler!.onSkipNext =
      () => container.read(audioPlayerProvider.notifier).playNext();
  audioPlayerHandler!.onSkipPrevious =
      () => container.read(audioPlayerProvider.notifier).playPrevious();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const App(),
    ),
  );
}

/// 把 assets/images/app_logo.png 提取到临时目录，并把文件路径写入全局
/// [appLogoArtUri]，供灵动岛胶囊左侧图标使用。
///
/// 若提取失败（如目录不可写），仅胶囊不显示图标，不影响播放，故吞掉异常。
Future<void> _prepareLogoArt() async {
  try {
    final byteData = await rootBundle.load('assets/images/app_logo.png');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/app_logo_art.png');
    await file.writeAsBytes(byteData.buffer.asUint8List());
    appLogoArtUri = Uri.file(file.path);
  } catch (e) {
    appLogoArtUri = null;
  }
}
