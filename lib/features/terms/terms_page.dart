import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/shared/responsive_layout.dart';
import 'user_agreement_content.dart';

/// 用户协议及免责声明页面
///
/// 首次启动时展示用户协议，用户需阅读5秒后才能点击"同意"进入应用。
/// 点击"同意"后通过回调通知调用方；点击"不同意"则退出应用。
class TermsPage extends StatefulWidget {
  /// 用户同意条款后的回调
  final VoidCallback onAccepted;

  const TermsPage({super.key, required this.onAccepted});

  @override
  State<TermsPage> createState() => _TermsPageState();
}

class _TermsPageState extends State<TermsPage> {
  /// 剩余倒计时秒数（0 表示可以同意）
  int _countdown = 5;

  /// 倒计时定时器
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // 启动5秒倒计时，每秒更新按钮文字
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown <= 1) {
        timer.cancel();
        setState(() => _countdown = 0);
      } else {
        setState(() => _countdown--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('用户协议及免责声明'),
        automaticallyImplyLeading: false,
      ),
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免协议文字铺满超宽屏
      body: SafeArea(
        child: MaxWidthContent(
          horizontalPadding: 0,
          child: Column(
            children: [
              // 协议内容（可滚动）
              const Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(24),
                  child: UserAgreementContent(),
                ),
              ),
              // 分割线
              Divider(color: colorScheme.outlineVariant),
              // 底部按钮区域
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // 不同意按钮 — 退出应用
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          SystemNavigator.pop();
                        },
                        child: const Text('不同意'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    // 同意按钮 — 倒计时结束后可点击
                    Expanded(
                      child: FilledButton(
                        onPressed: _countdown > 0
                            ? null
                            : () {
                                widget.onAccepted();
                              },
                        child: Text(
                          _countdown > 0
                              ? '请阅读条款(${_countdown}s)'
                              : '同意',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
