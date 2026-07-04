/// 音频路径映射工具
///
/// 将 Excel A列的小蓝本顺序号映射为 assets 中的 .opus 文件路径。
///
/// 映射规则：N → assets/audio/{N 补零至3位}.opus
///
/// 示例：
///   1   → assets/audio/001.opus
///   10  → assets/audio/010.opus
///   100 → assets/audio/100.opus
class AudioPathUtil {
  AudioPathUtil._();

  /// 根据小蓝本顺序号获取音频资源路径
  ///
  /// [blueBookOrder] 小蓝本顺序号（1~900）
  /// 返回对应的 assets 音频路径
  static String getAudioPath(int blueBookOrder) {
    final padded = blueBookOrder.toString().padLeft(3, '0');
    return 'assets/audio/$padded.opus';
  }
}
