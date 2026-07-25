import 'package:flutter/material.dart';

/// 共享响应式布局组件
///
/// 将子组件约束在最大宽度内并水平居中，避免桌面端（窗口较宽）下内容
/// 铺满超宽屏、文字过长。移动端屏幕本身较窄，约束不生效，行为保持不变。
class MaxWidthContent extends StatelessWidget {
  /// 子组件
  final Widget child;

  /// 内容最大宽度，默认 860
  final double maxWidth;

  /// 水平内边距，默认 0（各页面内部已自带 padding）
  final double horizontalPadding;

  const MaxWidthContent({
    super.key,
    required this.child,
    this.maxWidth = 860.0,
    this.horizontalPadding = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: child,
        ),
      ),
    );
  }
}
