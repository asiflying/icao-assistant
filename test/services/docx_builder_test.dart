import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/favorite_folder.dart';
import 'package:icao_assistant/data/models/sentence_model.dart';
import 'package:icao_assistant/data/models/study_settings.dart';
import 'package:icao_assistant/services/docx_builder.dart';

/// Word 导出内核测试
///
/// 覆盖验收点 ⑩ 的结构部分：4 个必需 part 齐全、`w:document` 带主命名空间、
/// 特殊字符被正确转义（`&` / `<` 不转义会让 Word 报「内容有问题」）。
void main() {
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
      englishText: 'Cleared for takeoff.',
      chineseText: '可以起飞。',
    ),
  ];

  Archive decode(List<int> bytes) => ZipDecoder().decodeBytes(bytes);

  ArchiveFile partOf(Archive archive, String name) =>
      archive.files.firstWhere((file) => file.name == name);

  test('生成包含 4 个必需 part 的 zip', () {
    final bytes = DocxBuilder.build(
      folder: folder,
      sentences: sentences,
      scope: ExportScope.both,
      generatedAt: DateTime(2026, 5, 19),
    );
    final archive = decode(bytes);
    final names = archive.files.map((file) => file.name).toSet();

    expect(names, contains('[Content_Types].xml'));
    expect(names, contains('_rels/.rels'));
    expect(names, contains('word/document.xml'));
    expect(names, contains('word/_rels/document.xml.rels'));
  });

  test('document.xml 带 w 主命名空间与 A4 页面设置', () {
    final bytes = DocxBuilder.build(
      folder: folder,
      sentences: sentences,
      scope: ExportScope.both,
      generatedAt: DateTime(2026, 5, 19),
    );
    final xml = utf8.decode(partOf(decode(bytes), 'word/document.xml').content);

    expect(
      xml,
      contains(
        'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"',
      ),
    );
    expect(xml, contains('<w:pgSz w:w="11906" w:h="16838"/>'));
    expect(xml, contains('w:top="1134"'));
  });

  test('句子文本中的 & 与 < 被转义（不破坏 XML）', () {
    final bytes = DocxBuilder.build(
      folder: folder,
      sentences: sentences,
      scope: ExportScope.both,
      generatedAt: DateTime(2026, 5, 19),
    );
    final xml = utf8.decode(partOf(decode(bytes), 'word/document.xml').content);

    expect(xml, contains('Stand by &amp; hold &lt;short>.'));
    expect(xml, isNot(contains('Stand by & hold')));
    // 收藏夹名同样需要转义
    expect(xml, contains('陆空通话 &amp; 数字'));
  });

  test('中英对照会输出英文行 + 换行 + 中文行', () {
    final bytes = DocxBuilder.build(
      folder: folder,
      sentences: sentences,
      scope: ExportScope.both,
      generatedAt: DateTime(2026, 5, 19),
    );
    final xml = utf8.decode(partOf(decode(bytes), 'word/document.xml').content);

    expect(xml, contains('Cleared for takeoff.'));
    expect(xml, contains('<w:br/>'));
    expect(xml, contains('可以起飞。'));
    expect(xml, contains('中英对照'));
  });

  test('仅中文不输出英文原文，仅英文不输出中文', () {
    final zhXml = utf8.decode(
      partOf(
        decode(
          DocxBuilder.build(
            folder: folder,
            sentences: sentences,
            scope: ExportScope.zh,
            generatedAt: DateTime(2026, 5, 19),
          ),
        ),
        'word/document.xml',
      ).content,
    );
    expect(zhXml, contains('可以起飞。'));
    expect(zhXml, isNot(contains('Cleared for takeoff.')));

    final enXml = utf8.decode(
      partOf(
        decode(
          DocxBuilder.build(
            folder: folder,
            sentences: sentences,
            scope: ExportScope.en,
            generatedAt: DateTime(2026, 5, 19),
          ),
        ),
        'word/document.xml',
      ).content,
    );
    expect(enXml, contains('Cleared for takeoff.'));
    expect(enXml, isNot(contains('可以起飞。')));
  });

  test('导出到真实目录后文件存在且可被重新解析（写盘自检）', () async {
    final bytes = DocxBuilder.build(
      folder: folder,
      sentences: sentences,
      scope: ExportScope.both,
      generatedAt: DateTime(2026, 5, 19),
    );
    // 用临时目录模拟 export_service 的落盘路径：写完必须 exists() 为 true，
    // 否则 UI 会向用户报「导出成功」但文件实际不存在（§10 易错点 3）。
    final directory = await Directory.systemTemp.createTemp('icao_docx_probe_');
    try {
      final file = File(
        '${directory.path}${Platform.pathSeparator}收藏夹导出.docx',
      );
      await file.writeAsBytes(bytes, flush: true);

      expect(await file.exists(), isTrue);
      expect(await file.length(), bytes.length);
      // 重新读回并解压，确认磁盘上的字节仍是合法 zip（4 个 part 齐全）
      final archive = decode(await file.readAsBytes());
      expect(
        archive.files.map((item) => item.name).toSet(),
        containsAll(<String>[
          '[Content_Types].xml',
          '_rels/.rels',
          'word/document.xml',
          'word/_rels/document.xml.rels',
        ]),
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
