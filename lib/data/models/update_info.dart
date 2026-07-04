/// 版本更新信息数据模型
///
/// 对应服务端 `/api/version` 接口返回的 data 字段。
class UpdateInfo {
  /// 版本号，如 "1.1.0"
  final String version;

  /// 更新说明
  final String updateNotes;

  /// APK 下载路径（相对路径，如 "/apks/icao-1.1.0.apk"）
  final String downloadUrl;

  /// 网盘链接（手动更新用）
  final String panLink;

  /// APK 文件大小（字节）
  final int fileSize;

  const UpdateInfo({
    required this.version,
    required this.updateNotes,
    required this.downloadUrl,
    required this.panLink,
    required this.fileSize,
  });

  /// 从 JSON Map 构造 UpdateInfo
  ///
  /// 服务端返回的字段为 snake_case，此处转换为 Dart camelCase。
  factory UpdateInfo.fromJson(Map<String, dynamic> json) {
    return UpdateInfo(
      version: json['version'] as String? ?? '',
      updateNotes: json['update_notes'] as String? ?? '',
      downloadUrl: json['download_url'] as String? ?? '',
      panLink: json['pan_link'] as String? ?? '',
      fileSize: json['file_size'] as int? ?? 0,
    );
  }

  @override
  String toString() {
    return 'UpdateInfo(version: $version, fileSize: $fileSize)';
  }
}
