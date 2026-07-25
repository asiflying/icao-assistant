import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import 'app.dart';

/// 应用入口
///
/// 初始化 ProviderScope 并启动应用。
void main() {
  // 必须在 WidgetsFlutterBinding 之前初始化 media_kit 后端，
  // 否则 Windows 上 just_audio 找不到平台实现。
  if (Platform.isWindows) {
    JustAudioMediaKit.ensureInitialized();
  }
  // 确保 Flutter 绑定初始化完成（用于 SharedPreferences 等异步初始化）
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: App(),
    ),
  );
}
