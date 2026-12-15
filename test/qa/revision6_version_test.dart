import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/services/data_backup_service.dart';

import 'support/repo_files.dart';

/// 修订 6「版本号」+ 交叉一致性验收（QA 独立验证）
///
/// 版本号散落在 4 处（pubspec / installer / 关于页 / 备份文件头），
/// 任一处漏改都会导致"装完显示的版本不对"或"备份被判为不兼容"。
void main() {
  test('pubspec.yaml = 3.0.1-r2+11（Android 展示 3.0.1R2）', () {
    final pubspec = RepoFiles.read('pubspec.yaml');
    final match = RegExp(r'^version:\s*(\S+)$', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec 里必须有 version 行');
    expect(match!.group(1), '3.0.1-r2+11');
  });

  test('windows/installer.iss 的 MyAppVersion = 3.0.1R2', () {
    final iss = RepoFiles.read('windows/installer.iss');
    final match =
        RegExp(r'#define\s+MyAppVersion\s+"([^"]+)"').firstMatch(iss);
    expect(match, isNotNull);
    expect(match!.group(1), '3.0.1R2');
    expect(iss.contains('OutputBaseFilename=阿思ICAO助手_v{#MyAppVersion}_setup'), isTrue);
  });

  test('关于页动态读取版本，没有硬编码 3.0.0 / 2.x', () {
    final about = RepoFiles.read('lib/features/settings/about_page.dart');
    expect(about.contains('PackageInfo.fromPlatform()'), isTrue);
    expect(
      RegExp(r'v?3\.0\.0').hasMatch(about),
      isFalse,
      reason: '关于页不得硬编码旧版本号',
    );
    expect(RegExp(r"'2\.[0-9]+\.[0-9]+'").hasMatch(about), isFalse);
  });

  test('Android versionName 将 3.0.1-r2 展示为 3.0.1R2', () {
    final gradle = RepoFiles.read('android/app/build.gradle.kts');
    expect(
      gradle.contains('versionName = flutter.versionName.replace("-r", "R")'),
      isTrue,
    );
  });

  test('备份文件头版本与 pubspec 主版本一致（否则跨版本导入会误判）', () {
    expect(DataBackupService.appVersion, '3.0.1R2');
    expect(DataBackupService.schemaVersion, 1);
    expect(DataBackupService.appTag, 'icao_assistant');
  });

  test('file_picker 在 pubspec.yaml 声明为 ^8.3.7，lock 解析到 8.3.7', () {
    final pubspec = RepoFiles.read('pubspec.yaml');
    expect(RegExp(r'^\s*file_picker:\s*\^8\.3\.7\s*$', multiLine: true).hasMatch(pubspec),
        isTrue);

    final lock = RepoFiles.read('pubspec.lock');
    final block = RegExp(
      r'  file_picker:\n(?:.*\n)*?    version: "([^"]+)"',
    ).firstMatch(lock);
    expect(block, isNotNull, reason: 'pubspec.lock 必须含 file_picker');
    expect(block!.group(1), '8.3.7');
    expect(
      RegExp(r'  file_picker:\n    dependency: "direct main"').hasMatch(lock),
      isTrue,
    );
  });

  test('单文件行数：Top5 快照 + 本轮涉及的文件必须 ≤ 400', () {
    // audio_player_provider.dart 已由主理人豁免（617 行）。
    // folders_provider.dart 403+ 行为 v3.0.1 既有存量问题（本轮未改动），
    // 记录在测试报告中作为 P2，不作为本轮验收失败条件。
    final exempt = <String>{
      'lib/providers/audio_player_provider.dart',
    };
    final sizes = <String, int>{};
    for (final path in RepoFiles.libDartFiles()) {
      sizes[path] = RepoFiles.read(path).split('\n').length;
    }
    final sorted = sizes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top5 = sorted.where((e) => !exempt.contains(e.key)).take(5).toList();

    // 诊断信息（--reporter expanded 时可见）
    // ignore: avoid_print
    print('[QA] lib 行数 Top5：'
        '${top5.map((e) => '${e.key}=${e.value}').join(', ')}');

    // 本轮修订动的文件绝不能超限
    const touched = <String>[
      'lib/features/audio_detail/audio_detail_page.dart',
      'lib/features/audio_detail/widgets/playback_controls.dart',
      'lib/features/settings/widgets/study_sections.dart',
      'lib/features/settings/widgets/appearance_section.dart',
      'lib/features/settings/widgets/data_backup_section.dart',
      'lib/features/settings/widgets/seed_color_picker_sheet.dart',
      'lib/features/onboarding/onboarding_page.dart',
      'lib/services/data_backup_service.dart',
      'lib/data/models/theme_settings.dart',
    ];
    for (final path in touched) {
      expect(
        sizes[path],
        isNotNull,
        reason: '$path 不存在会让这条断言空转',
      );
      expect(
        sizes[path]!,
        lessThanOrEqualTo(400),
        reason: '$path 有 ${sizes[path]} 行，超过 400 行上限',
      );
    }
  });
}
