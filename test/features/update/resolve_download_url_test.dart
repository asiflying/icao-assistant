import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/data/models/update_info.dart';
import 'package:icao_assistant/features/update/update_dialog.dart';

/// 构造测试用 UpdateInfo（五个字段必须全部给出）。
UpdateInfo _buildInfo({
  required String downloadUrl,
  required String panLink,
}) {
  return UpdateInfo(
    version: '3.0.1',
    updateNotes: '修复自动更新下载地址为空的问题',
    downloadUrl: downloadUrl,
    panLink: panLink,
    fileSize: 81238256,
  );
}

void main() {
  group('resolveUpdateDownloadUrl', () {
    test('downloadUrl 非空时优先返回 downloadUrl', () {
      const directUrl =
          'https://github.com/AsiFlying/ICAO-Helper/releases/download/'
          'v3.0.1/app-release.apk';
      final info = _buildInfo(downloadUrl: directUrl, panLink: 'https://pan.baidu.com/s/abc');

      expect(resolveUpdateDownloadUrl(info), directUrl);
    });

    test('downloadUrl 为空且 panLink 有值时回落到 panLink', () {
      const panLink =
          'https://github.com/AsiFlying/ICAO-Helper/releases/download/'
          'v3.0.1/app-release.apk';
      final info = _buildInfo(downloadUrl: '', panLink: panLink);

      expect(resolveUpdateDownloadUrl(info), panLink);
    });

    test('downloadUrl 与 panLink 均为空时返回空字符串', () {
      final info = _buildInfo(downloadUrl: '', panLink: '');

      expect(resolveUpdateDownloadUrl(info), '');
    });
  });
}
