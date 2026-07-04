import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

/// 应用入口
///
/// 初始化 ProviderScope 并启动应用。
void main() {
  // 确保 Flutter 绑定初始化完成（用于 SharedPreferences 等异步初始化）
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: App(),
    ),
  );
}
