import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/services/update_service.dart';

void main() {
  group('VersionUtils.compareVersions', () {
    test('相同版本返回 0', () {
      expect(VersionUtils.compareVersions('1.0.0', '1.0.0'), 0);
      expect(VersionUtils.compareVersions('1.1.0', '1.1.0'), 0);
      expect(VersionUtils.compareVersions('2.3.4', '2.3.4'), 0);
    });

    test('v1 < v2 返回负数', () {
      expect(VersionUtils.compareVersions('1.0.0', '1.0.1'), lessThan(0));
      expect(VersionUtils.compareVersions('1.0.0', '1.1.0'), lessThan(0));
      expect(VersionUtils.compareVersions('1.0.0', '2.0.0'), lessThan(0));
      expect(VersionUtils.compareVersions('1.9.9', '2.0.0'), lessThan(0));
    });

    test('v1 > v2 返回正数', () {
      expect(VersionUtils.compareVersions('1.0.1', '1.0.0'), greaterThan(0));
      expect(VersionUtils.compareVersions('1.1.0', '1.0.0'), greaterThan(0));
      expect(VersionUtils.compareVersions('2.0.0', '1.0.0'), greaterThan(0));
      expect(VersionUtils.compareVersions('2.0.0', '1.9.9'), greaterThan(0));
    });
  });

  group('VersionUtils.needsUpdate', () {
    test('patch 版本升级 → needsUpdate = true', () {
      expect(VersionUtils.needsUpdate('1.0.0', '1.0.1'), isTrue);
    });

    test('minor 版本升级 → needsUpdate = true', () {
      expect(VersionUtils.needsUpdate('1.0.0', '1.1.0'), isTrue);
    });

    test('major 版本升级 → needsUpdate = true', () {
      expect(VersionUtils.needsUpdate('1.0.0', '2.0.0'), isTrue);
    });

    test('相同版本 → needsUpdate = false', () {
      expect(VersionUtils.needsUpdate('1.1.0', '1.1.0'), isFalse);
    });

    test('当前版本更高 → needsUpdate = false', () {
      expect(VersionUtils.needsUpdate('1.1.0', '1.0.0'), isFalse);
      expect(VersionUtils.needsUpdate('2.0.0', '1.9.9'), isFalse);
    });

    test('忽略 build number → needsUpdate = false', () {
      // build number 不参与比较
      expect(VersionUtils.needsUpdate('1.0.0+1', '1.0.0+2'), isFalse);
      expect(VersionUtils.needsUpdate('1.0.0+5', '1.0.0+1'), isFalse);
    });

    test('忽略 build number 但版本号不同 → 仍需更新', () {
      expect(VersionUtils.needsUpdate('1.0.0+1', '1.0.1+1'), isTrue);
      expect(VersionUtils.needsUpdate('1.0.0+1', '1.1.0+2'), isTrue);
    });

    test('两段版本号 vs 三段版本号', () {
      // "1.0" 等价于 "1.0.0"
      expect(VersionUtils.needsUpdate('1.0', '1.0.0'), isFalse);
      expect(VersionUtils.needsUpdate('1.0', '1.0.1'), isTrue);
      expect(VersionUtils.needsUpdate('1.0.0', '1.1'), isTrue);
    });
  });
}
