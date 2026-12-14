import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../core/utils/date_util.dart';
import '../data/models/favorite_folder.dart';
import '../data/models/sentence_model.dart';
import '../data/models/study_settings.dart';

/// 最小 OOXML（.docx）生成器
///
/// 只产出 4 个必需的 part（`docs/architecture-v3.0.1.md` §11）：
/// 1. `[Content_Types].xml`
/// 2. `_rels/.rels`
/// 3. `word/document.xml`
/// 4. `word/_rels/document.xml.rels`
///
/// 不引入 `word/styles.xml`：全部格式用内联 `w:rPr` / `w:pPr` 表达，
/// Word / WPS 均可正常渲染，part 数最少 = 出错面最小。
///
/// 用 [XmlBuilder] 而不是字符串拼接：句子文本里出现 `&`、`<`、引号时
/// 会被自动转义（§10 易错点 3），否则生成的 docx 会提示「内容有问题」。
class DocxBuilder {
  DocxBuilder._();

  /// WordprocessingML 主命名空间（**必须**带，否则 Word 拒绝解析）
  static const String _wordNs =
      'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

  /// 页面尺寸：A4（单位 twip）
  static const String _pageWidth = '11906';
  static const String _pageHeight = '16838';

  /// 页边距：2cm ≈ 1134 twip，打印友好
  static const String _margin = '1134';

  /// 生成 .docx 字节
  static Uint8List build({
    required FavoriteFolder folder,
    required List<Sentence> sentences,
    required ExportScope scope,
    required DateTime generatedAt,
  }) {
    final parts = <String, String>{
      '[Content_Types].xml': _contentTypesXml(),
      '_rels/.rels': _rootRelsXml(),
      'word/document.xml': _documentXml(
        folder: folder,
        sentences: sentences,
        scope: scope,
        generatedAt: generatedAt,
      ),
      'word/_rels/document.xml.rels': _documentRelsXml(),
    };

    final archive = Archive();
    parts.forEach((name, content) {
      final bytes = Uint8List.fromList(utf8.encode(content));
      archive.addFile(ArchiveFile.bytes(name, bytes));
    });
    return ZipEncoder().encodeBytes(archive);
  }

  /// `[Content_Types].xml`
  static String _contentTypesXml() {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    builder.element('Types', nest: () {
      builder.attribute(
        'xmlns',
        'http://schemas.openxmlformats.org/package/2006/content-types',
      );
      builder.element('Default', nest: () {
        builder.attribute('Extension', 'rels');
        builder.attribute(
          'ContentType',
          'application/vnd.openxmlformats-package.relationships+xml',
        );
      });
      builder.element('Default', nest: () {
        builder.attribute('Extension', 'xml');
        builder.attribute('ContentType', 'application/xml');
      });
      builder.element('Override', nest: () {
        builder.attribute('PartName', '/word/document.xml');
        builder.attribute(
          'ContentType',
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml',
        );
      });
    });
    return builder.buildDocument().toXmlString();
  }

  /// `_rels/.rels`
  static String _rootRelsXml() {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    builder.element('Relationships', nest: () {
      builder.attribute(
        'xmlns',
        'http://schemas.openxmlformats.org/package/2006/relationships',
      );
      builder.element('Relationship', nest: () {
        builder.attribute('Id', 'rId1');
        builder.attribute(
          'Type',
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
        );
        builder.attribute('Target', 'word/document.xml');
      });
    });
    return builder.buildDocument().toXmlString();
  }

  /// `word/_rels/document.xml.rels`（无外部引用，空关系集）
  static String _documentRelsXml() {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    builder.element('Relationships', nest: () {
      builder.attribute(
        'xmlns',
        'http://schemas.openxmlformats.org/package/2006/relationships',
      );
    });
    return builder.buildDocument().toXmlString();
  }

  /// `word/document.xml`
  static String _documentXml({
    required FavoriteFolder folder,
    required List<Sentence> sentences,
    required ExportScope scope,
    required DateTime generatedAt,
  }) {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    builder.element('w:document', nest: () {
      builder.attribute('xmlns:w', _wordNs);
      builder.element('w:body', nest: () {
        // 标题：收藏夹名（18pt 加粗居中）
        _paragraph(
          builder,
          () => _run(
            builder,
            folder.name,
            bold: true,
            halfPoints: 36,
            ascii: 'Times New Roman',
            eastAsia: '宋体',
          ),
          align: 'center',
          spacingAfter: 80,
        );
        // 副标题：导出日期 · 句数 · 范围（9pt 灰色）
        final subtitle = '${DateUtil.formatDate(generatedAt)} · '
            '${sentences.length} 句 · ${scope.label}';
        _paragraph(
          builder,
          () => _run(
            builder,
            subtitle,
            halfPoints: 18,
            colorHex: '666666',
            ascii: 'Times New Roman',
            eastAsia: '宋体',
          ),
          align: 'center',
          spacingAfter: 320,
        );
        // 正文：按夹内顺序逐句
        for (var index = 0; index < sentences.length; index++) {
          final sentence = sentences[index];
          _paragraph(builder, () {
            switch (scope) {
              case ExportScope.en:
                _run(builder, '${index + 1}. ${sentence.englishText}');
              case ExportScope.zh:
                _run(
                  builder,
                  '${index + 1}. ${sentence.chineseText}',
                  ascii: '宋体',
                  eastAsia: '宋体',
                );
              case ExportScope.both:
                _run(builder, '${index + 1}. ${sentence.englishText}');
                // 中英分行：换行后中文缩进两格，便于打印对照
                builder.element('w:r', nest: () {
                  builder.element('w:br');
                });
                _run(
                  builder,
                  '　　${sentence.chineseText}',
                  ascii: '宋体',
                  eastAsia: '宋体',
                );
            }
          });
        }
        // 页面设置（A4 + 2cm 页边距）
        builder.element('w:sectPr', nest: () {
          builder.element('w:pgSz', nest: () {
            builder.attribute('w:w', _pageWidth);
            builder.attribute('w:h', _pageHeight);
          });
          builder.element('w:pgMar', nest: () {
            builder.attribute('w:top', _margin);
            builder.attribute('w:right', _margin);
            builder.attribute('w:bottom', _margin);
            builder.attribute('w:left', _margin);
            builder.attribute('w:header', '851');
            builder.attribute('w:footer', '992');
            builder.attribute('w:gutter', '0');
          });
        });
      });
    });
    return builder.buildDocument().toXmlString();
  }

  /// 段落（默认左对齐、段后 160 twip ≈ 8pt）
  static void _paragraph(
    XmlBuilder builder,
    void Function() nest, {
    String? align,
    int spacingAfter = 160,
  }) {
    builder.element('w:p', nest: () {
      builder.element('w:pPr', nest: () {
        builder.element('w:spacing', nest: () {
          builder.attribute('w:after', '$spacingAfter');
        });
        if (align != null) {
          builder.element('w:jc', nest: () {
            builder.attribute('w:val', align);
          });
        }
      });
      nest();
    });
  }

  /// 文本 run（默认 11pt = 22 half-point）
  static void _run(
    XmlBuilder builder,
    String text, {
    bool bold = false,
    int halfPoints = 22,
    String ascii = 'Times New Roman',
    String eastAsia = '宋体',
    String? colorHex,
  }) {
    builder.element('w:r', nest: () {
      builder.element('w:rPr', nest: () {
        builder.element('w:rFonts', nest: () {
          builder.attribute('w:ascii', ascii);
          builder.attribute('w:eastAsia', eastAsia);
          builder.attribute('w:hAnsi', ascii);
        });
        if (bold) {
          builder.element('w:b');
        }
        if (colorHex != null) {
          builder.element('w:color', nest: () {
            builder.attribute('w:val', colorHex);
          });
        }
        builder.element('w:sz', nest: () {
          builder.attribute('w:val', '$halfPoints');
        });
        builder.element('w:szCs', nest: () {
          builder.attribute('w:val', '$halfPoints');
        });
      });
      builder.element('w:t', nest: () {
        // 保留前导全角空格（中文缩进），否则 Word 会吃掉行首空白
        builder.attribute('xml:space', 'preserve');
        builder.text(text);
      });
    });
  }
}
