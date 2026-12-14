import 'dart:io';

/// 仓储文件读取工具（QA 独立验证用）
///
/// 部分验收点是「全仓不得再出现某段文案 / 某个 import」这类**源码级**断言，
/// 靠 widget test 测不到（代码不在渲染路径上），因此需要直接读源码。
/// 这里统一负责「定位仓库根目录 → 读文件」，避免每个测试各自猜路径。
class RepoFiles {
  RepoFiles._();

  /// 仓库根目录（含 `pubspec.yaml` 的最近祖先）
  ///
  /// `flutter test` 的进程工作目录是包根，但为稳妥仍向上回溯查找，
  /// 支持从子目录或 IDE 单文件调试运行。
  static Directory get root {
    var dir = Directory.current;
    for (var i = 0; i < 8; i++) {
      if (File('${dir.path}${Platform.pathSeparator}pubspec.yaml').existsSync()) {
        return dir;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
    return Directory.current;
  }

  /// 读取仓库内相对路径的文本文件（行尾统一为 `\n`，便于跨平台断言）
  static String read(String relativePath) {
    final file = File('${root.path}${Platform.pathSeparator}$relativePath');
    if (!file.existsSync()) {
      throw StateError('文件不存在：${file.path}');
    }
    return file.readAsStringSync().replaceAll('\r\n', '\n');
  }

  /// 递归列出 `lib/` 下全部 `.dart` 文件（相对路径，正斜杠）
  static List<String> libDartFiles({String subDir = 'lib'}) {
    final base = Directory(
      '${root.path}${Platform.pathSeparator}'
      '${subDir.replaceAll('/', Platform.pathSeparator)}',
    );
    if (!base.existsSync()) return const <String>[];
    final prefix = '${root.path}${Platform.pathSeparator}';
    return base
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .map((file) => file.path.substring(prefix.length).replaceAll('\\', '/'))
        .toList()
      ..sort();
  }
}
