import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/update_info.dart';

void main() {
  group('UpdateInfo.fromJson', () {
    test('完整 JSON 正确解析所有字段', () {
      final json = {
        'version': '1.1.0',
        'update_notes': '1. 新增一言功能\n2. 修复音频播放bug',
        'download_url': '/apks/icao-1.1.0.apk',
        'pan_link': 'https://pan.baidu.com/s/xxxxx',
        'file_size': 196796278,
      };

      final info = UpdateInfo.fromJson(json);

      expect(info.version, '1.1.0');
      expect(info.updateNotes, '1. 新增一言功能\n2. 修复音频播放bug');
      expect(info.downloadUrl, '/apks/icao-1.1.0.apk');
      expect(info.panLink, 'https://pan.baidu.com/s/xxxxx');
      expect(info.fileSize, 196796278);
    });

    test('缺少 pan_link 时默认空字符串', () {
      final json = {
        'version': '1.0.0',
        'update_notes': '初始版本',
        'download_url': '/apks/icao-1.0.0.apk',
        'file_size': 1024,
      };

      final info = UpdateInfo.fromJson(json);

      expect(info.version, '1.0.0');
      expect(info.panLink, '');
      expect(info.fileSize, 1024);
    });

    test('缺少 file_size 时默认 0', () {
      final json = {
        'version': '1.0.0',
        'update_notes': 'test',
        'download_url': '/apks/test.apk',
        'pan_link': '',
      };

      final info = UpdateInfo.fromJson(json);

      expect(info.fileSize, 0);
    });

    test('snake_case 字段正确映射到 camelCase 属性', () {
      final json = {
        'version': '2.0.0',
        'update_notes': 'notes',
        'download_url': 'url',
        'pan_link': 'link',
        'file_size': 999,
      };

      final info = UpdateInfo.fromJson(json);

      // snake_case → camelCase 映射验证
      expect(info.updateNotes, 'notes'); // update_notes → updateNotes
      expect(info.downloadUrl, 'url'); // download_url → downloadUrl
      expect(info.panLink, 'link'); // pan_link → panLink
      expect(info.fileSize, 999); // file_size → fileSize
    });

    test('所有字段缺失时使用默认值', () {
      final json = <String, dynamic>{};

      final info = UpdateInfo.fromJson(json);

      expect(info.version, '');
      expect(info.updateNotes, '');
      expect(info.downloadUrl, '');
      expect(info.panLink, '');
      expect(info.fileSize, 0);
    });

    test('toString 包含版本号', () {
      final info = const UpdateInfo(
        version: '1.2.3',
        updateNotes: '',
        downloadUrl: '',
        panLink: '',
        fileSize: 0,
      );

      expect(info.toString(), contains('1.2.3'));
    });
  });
}
