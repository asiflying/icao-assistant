import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/theme_settings.dart';
import '../../../providers/theme_provider.dart';

/// 自定义主题色取色面板
///
/// 交互：HSV 三个滑块 + HEX 输入 + 实时色块预览。
/// 「实时预览」的实现取舍：色块随滑块实时变化，**整站主题在松手
/// （`onChangeEnd`）时应用** —— 每帧写一次 SharedPreferences 会造成
/// 磁盘写风暴，松手应用同样是即时反馈。
class SeedColorPickerSheet extends ConsumerStatefulWidget {
  /// 打开面板时的初始颜色
  final Color initialColor;

  /// 打开面板时的主题色**来源**（system / preset / custom）
  ///
  /// 取消时要连「来源」一起还原：用户原本是「预设色板」，拖了滑块再取消，
  /// 若只还原颜色不改来源，会静默变成「自定义」（虽然颜色一样，但语义已变）。
  final SeedMode initialMode;

  const SeedColorPickerSheet({
    super.key,
    required this.initialColor,
    this.initialMode = SeedMode.custom,
  });

  /// 弹出面板
  static Future<void> show(
    BuildContext context, {
    required Color initialColor,
    SeedMode initialMode = SeedMode.custom,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SeedColorPickerSheet(
        initialColor: initialColor,
        initialMode: initialMode,
      ),
    );
  }

  @override
  ConsumerState<SeedColorPickerSheet> createState() =>
      _SeedColorPickerSheetState();
}

class _SeedColorPickerSheetState extends ConsumerState<SeedColorPickerSheet> {
  late HSVColor _hsv;
  late final TextEditingController _hexController;
  String? _hexError;

  /// 是否已改动过（取消时用于还原）
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    _hexController = TextEditingController(text: _hexOf(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  Color get _color => _hsv.toColor();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('自定义主题色', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            // 预览色块
            Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _color,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _hexOf(_color),
                style: TextStyle(
                  // 预览块底色是用户随手拖出来的任意色，colorScheme 里没有
                  // 能保证对比度的前景色，只能按底色明度在黑/白之间二选一。
                  color: ThemeData.estimateBrightnessForColor(_color) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildSlider(
              label: '色相',
              value: _hsv.hue,
              max: 360,
              onChanged: (value) => _update(_hsv.withHue(value)),
            ),
            _buildSlider(
              label: '饱和度',
              value: _hsv.saturation,
              max: 1,
              onChanged: (value) => _update(_hsv.withSaturation(value)),
            ),
            _buildSlider(
              label: '亮度',
              value: _hsv.value,
              max: 1,
              onChanged: (value) => _update(_hsv.withValue(value)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _hexController,
              decoration: InputDecoration(
                labelText: 'HEX（#RRGGBB）',
                errorText: _hexError,
                prefixIcon: const Icon(Icons.tag),
              ),
              inputFormatters: [LengthLimitingTextInputFormatter(9)],
              onSubmitted: _applyHex,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancel,
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      _apply(_color);
                      Navigator.of(context).pop();
                    },
                    child: const Text('应用'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '取消会还原为打开面板前的主题色',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlider({
    required String label,
    required double value,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(width: 56, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            onChanged: onChanged,
            onChangeEnd: (_) {
              // 松手才写入磁盘：避免拖动过程中每帧写一次偏好
              _apply(_color);
            },
          ),
        ),
      ],
    );
  }

  /// 拖动时只更新本地预览（不落盘）
  void _update(HSVColor next) {
    setState(() {
      _hsv = next;
      _changed = true;
      _hexError = null;
      _hexController.text = _hexOf(next.toColor());
    });
  }

  /// 应用为全局主题色
  void _apply(Color color) {
    ref.read(themeProvider.notifier).setSeed(SeedMode.custom, color);
    _changed = true;
  }

  /// HEX 输入解析
  void _applyHex(String raw) {
    final text = raw.trim().replaceFirst('#', '');
    if (text.length != 6) {
      setState(() => _hexError = '请输入 6 位十六进制颜色');
      return;
    }
    final value = int.tryParse(text, radix: 16);
    if (value == null) {
      setState(() => _hexError = '颜色格式不正确');
      return;
    }
    final color = Color(0xFF000000 | value);
    setState(() {
      _hsv = HSVColor.fromColor(color);
      _hexError = null;
    });
    _apply(color);
  }

  /// 取消：还原为打开面板前的「来源 + 颜色」
  void _cancel() {
    if (_changed) {
      final notifier = ref.read(themeProvider.notifier);
      switch (widget.initialMode) {
        case SeedMode.system:
          // 原本跟随系统取色：回到系统动态色，不额外写种子色
          notifier.useSystemSeed();
        case SeedMode.preset:
          notifier.setSeed(SeedMode.preset, widget.initialColor);
        case SeedMode.custom:
          notifier.setSeed(SeedMode.custom, widget.initialColor);
      }
    }
    Navigator.of(context).pop();
  }

  /// `#RRGGBB`
  static String _hexOf(Color color) {
    final value = color.toARGB32() & 0x00FFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
