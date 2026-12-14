import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/favorite_folder.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/data/models/study_settings.dart';
import 'package:icao_assistant/services/export_service.dart';

/// 修订 2 的下游链路验收（QA 独立验证）
///
/// 设置页的导出按钮最终调用 `FolderExporter.export` → `ExportService.exportFolder`。
/// 这一段是**真实文件 IO**，在 widget test 的 FakeAsync 里永远不会完成，
/// 因此单独用普通 test + mock path_provider 验证"确实写出了可用的 docx"。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('icao_export_e2e');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return tempDir.path;
      }
      return null;
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('exportFolder 真实写盘：docx 存在且是 ZIP 容器（PK 头）', () async {
    final folder = FavoriteFolder(
      id: 'a',
      name: '我的收藏',
      sentenceIds: const <int>[100, 200],
      createdAt: DateTime(2026),
    );
    final result = await const ExportService().exportFolder(
      folder,
      _sentences,
      ExportScope.both,
    );

    expect(result.ok, isTrue, reason: '${result.error}');
    final file = File(result.path!);
    expect(await file.exists(), isTrue);
    final bytes = await file.readAsBytes();
    expect(bytes.length, greaterThan(1000), reason: '不应为空壳 docx');
    // docx = ZIP，前两字节固定 0x50 0x4B（"PK"）
    expect(bytes.take(2).toList(), <int>[0x50, 0x4B]);
  });

  test('句子全部失效 → 空夹错误，不写文件', () async {
    final folder = FavoriteFolder(
      id: 'a',
      name: '旧夹',
      sentenceIds: const <int>[999],
      createdAt: DateTime(2026),
    );
    final result = await const ExportService().exportFolder(
      folder,
      _sentences,
      ExportScope.both,
    );

    expect(result.ok, isFalse);
    expect(result.error, ExportError.emptyFolder);
    expect(result.skippedCount, 1);
    final docx = tempDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.docx'));
    expect(docx, isEmpty, reason: '失败时不应留下半成品文件');
  });
}

const List<Sentence> _sentences = <Sentence>[
  Sentence(
    blueBookOrder: 100,
    levelOrder: 100,
    level: 2,
    englishText: 'Alpha sentence.',
    chineseText: '句子甲',
  ),
  Sentence(
    blueBookOrder: 200,
    levelOrder: 200,
    level: 3,
    englishText: 'Bravo sentence.',
    chineseText: '句子乙',
  ),
];
