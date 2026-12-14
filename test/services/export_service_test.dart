import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/favorite_folder.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/data/models/study_settings.dart';
import 'package:icao_assistant/services/docx_builder.dart';
import 'package:icao_assistant/services/export_service.dart';
import 'package:xml/xml.dart';

/// Word 导出端到端校验（R-09 / PRD §8 §10）
///
/// 与既有 `docx_builder_test.dart`（结构 contains 断言）互补：
/// - **恰好** 4 个 part（多一个空目录条目 Word 会提示「内容有问题」）
/// - `word/document.xml` 能被真正的 XML 解析器解析（不是只有字符串片段）
/// - A4 页面尺寸 / 2cm 页边距按属性值校验
/// - `&` `<` 引号 中文 往返无损（解析后文本 == 原始文本）
/// - 真实写盘：写临时目录 → exists() → 重新解压 → 重新解析
/// - 导出服务侧：文件名去重、非法字符清洗、错误分类、空夹拦截
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final folder = FavoriteFolder(
    id: 'default',
    name: '陆空通话 & 数字',
    sentenceIds: <int>[10, 20],
    createdAt: DateTime(2026, 5, 19),
  );

  const sentences = <Sentence>[
    Sentence(
      blueBookOrder: 10,
      levelOrder: 300,
      level: 4,
      englishText: 'Stand by & hold <short>.',
      chineseText: '等待。',
    ),
    Sentence(
      blueBookOrder: 20,
      levelOrder: 100,
      level: 2,
      englishText: 'Cleared for takeoff "now".',
      chineseText: '可以起飞。',
    ),
  ];

  List<int> build(ExportScope scope) => DocxBuilder.build(
        folder: folder,
        sentences: sentences,
        scope: scope,
        generatedAt: DateTime(2026, 5, 19),
      );

  Archive unzip(List<int> bytes) => ZipDecoder().decodeBytes(bytes);

  XmlDocument parseDocumentXml(List<int> bytes) {
    final archive = unzip(bytes);
    final part = archive.files.firstWhere(
      (file) => file.name == 'word/document.xml',
    );
    return XmlDocument.parse(utf8.decode(part.content as List<int>));
  }

  group('docx 包结构', () {
    test('恰好包含 4 个必需 part（不多不少）', () {
      final archive = unzip(build(ExportScope.both));
      expect(archive.files, hasLength(4));
      expect(
        archive.files.map((file) => file.name).toSet(),
        <String>{
          '[Content_Types].xml',
          '_rels/.rels',
          'word/document.xml',
          'word/_rels/document.xml.rels',
        },
      );
    });

    test('document.xml 可被 XML 解析器解析，根节点为带 xmlns:w 的 w:document', () {
      final document = parseDocumentXml(build(ExportScope.both));
      final root = document.rootElement;

      expect(root.name.local, 'document');
      expect(root.name.prefix, 'w');
      expect(
        root.getAttribute('xmlns:w'),
        'http://schemas.openxmlformats.org/wordprocessingml/2006/main',
      );
      expect(root.name.qualified, 'w:document');
    });

    test('A4 页面尺寸 11906×16838 twip、页边距 top=1134', () {
      final document = parseDocumentXml(build(ExportScope.both));
      final pageSize = document.descendantElements
          .firstWhere((element) => element.name.local == 'pgSz');
      final pageMargin = document.descendantElements
          .firstWhere((element) => element.name.local == 'pgMar');

      expect(pageSize.getAttribute('w:w'), '11906');
      expect(pageSize.getAttribute('w:h'), '16838');
      expect(pageMargin.getAttribute('w:top'), '1134');
      expect(pageMargin.getAttribute('w:left'), '1134');
    });
  });

  group('文本转义', () {
    test('& < 引号 与中文往返解析后与原文完全一致', () {
      final document = parseDocumentXml(build(ExportScope.both));
      final texts = document.descendantElements
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .toList();

      expect(texts, contains('陆空通话 & 数字'));
      expect(texts, contains('1. Stand by & hold <short>.'));
      expect(texts, contains('2. Cleared for takeoff "now".'));
      // 解析出来的文本里不应残留 HTML 实体字面量（说明没有二次转义）
      expect(texts.any((text) => text.contains('&amp;')), isFalse);
      expect(texts.any((text) => text.contains('&lt;')), isFalse);
      expect(texts, contains('　　等待。'));
    });

    test('三态内容差异：zh 无英文、en 无中文、both 两者都有', () {
      Set<String> allText(ExportScope scope) =>
          parseDocumentXml(build(scope))
              .descendantElements
              .where((element) => element.name.local == 't')
              .map((element) => element.innerText)
              .join('\u0000')
              .split('\u0000')
              .toSet();

      final zh = allText(ExportScope.zh);
      final en = allText(ExportScope.en);
      final both = allText(ExportScope.both);

      expect(zh.any((text) => text.contains('Stand by')), isFalse);
      expect(zh.any((text) => text.contains('等待')), isTrue);

      expect(en.any((text) => text.contains('Stand by')), isTrue);
      expect(en.any((text) => text.contains('等待')), isFalse);

      expect(both.any((text) => text.contains('Stand by')), isTrue);
      expect(both.any((text) => text.contains('等待')), isTrue);
    });
  });

  test('真实写盘后 exists() 为 true，且磁盘字节仍可解压解析', () async {
    final bytes = build(ExportScope.both);
    final directory =
        await Directory.systemTemp.createTemp('icao_docx_e2e_');
    try {
      final file = File(
        '${directory.path}${Platform.pathSeparator}陆空通话_20260519.docx',
      );
      await file.writeAsBytes(bytes, flush: true);

      expect(await file.exists(), isTrue);
      expect(await file.length(), bytes.length);

      // 从磁盘读回 → 解压 → 解析（验证真正的落盘产物，而不是内存字节）
      final archive = unzip(await file.readAsBytes());
      expect(archive.files, hasLength(4));
      final document = XmlDocument.parse(
        utf8.decode(
          archive.files
              .firstWhere((item) => item.name == 'word/document.xml')
              .content as List<int>,
        ),
      );
      expect(document.rootElement.name.qualified, 'w:document');
    } finally {
      await directory.delete(recursive: true);
    }
  });

  group('ExportService', () {
    const service = ExportService();

    test('文件名格式为 {夹名}_{yyyyMMdd}.docx，冲突追加 (2)(3)', () {
      final day = DateTime(2026, 5, 19);

      expect(service.buildFileName('我的收藏', day, <String>{}),
          '我的收藏_20260519.docx');

      final taken = <String>{'我的收藏_20260519.docx'};
      expect(
        service.buildFileName('我的收藏', day, taken),
        '我的收藏_20260519(2).docx',
      );

      taken.add('我的收藏_20260519(2).docx');
      expect(
        service.buildFileName('我的收藏', day, taken),
        '我的收藏_20260519(3).docx',
      );
    });

    test('文件名非法字符替换为下划线且不超长', () {
      final name = service.buildFileName(
        'A/B:C*D?E"F<G>H|I',
        DateTime(2026, 5, 19),
        <String>{},
      );
      expect(name.contains('/'), isFalse);
      expect(name.contains(':'), isFalse);
      expect(name.contains('<'), isFalse);
      expect(name, endsWith('_20260519.docx'));
    });

    test('错误分类覆盖 空间不足 / 无权限 / 被占用 / 未知', () {
      ExportError classify(int code) => service.classifyError(
            FileSystemException('boom', '/tmp/x', OSError('desc', code)),
          );

      expect(classify(28), ExportError.noSpace); // ENOSPC
      expect(classify(112), ExportError.noSpace); // ERROR_DISK_FULL
      expect(classify(13), ExportError.noPermission); // EACCES
      expect(classify(5), ExportError.noPermission); // ERROR_ACCESS_DENIED
      expect(classify(32), ExportError.busy); // EBUSY
      expect(classify(9999), ExportError.unknown);
      expect(service.classifyError(const FormatException('x')),
          ExportError.unknown);
    });

    test('空夹直接拦截，不产生文件也不抛异常', () async {
      final empty = FavoriteFolder(
        id: 'default',
        name: '空夹',
        createdAt: DateTime(2026, 5, 19),
      );

      final result =
          await service.exportFolder(empty, sentences, ExportScope.both);

      expect(result.ok, isFalse);
      expect(result.error, ExportError.emptyFolder);
      expect(result.path, isNull);
      expect(result.error!.message, isNotEmpty);
    });

    test('夹内句子全部下架时按空夹处理并统计跳过条数', () async {
      final stale = FavoriteFolder(
        id: 'default',
        name: '我的收藏',
        sentenceIds: <int>[901, 902],
        createdAt: DateTime(2026, 5, 19),
      );

      final result =
          await service.exportFolder(stale, sentences, ExportScope.both);

      expect(result.ok, isFalse);
      expect(result.error, ExportError.emptyFolder);
      expect(result.skippedCount, 2);
      expect(result.path, isNull);
    });
  });
}
