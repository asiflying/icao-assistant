import 'package:flutter/material.dart';

import '../../widgets/shared/responsive_layout.dart';
import 'user_agreement_content.dart';

/// 用户协议及免责声明页面（设置页入口）
///
/// 纯展示页面，不含倒计时和按钮。
/// 通过 GoRouter 路由 /user-agreement 进入，左上角自带返回按钮。
class UserAgreementPage extends StatelessWidget {
  const UserAgreementPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('用户协议及免责声明'),
      ),
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免协议文字铺满超宽屏
      body: const SafeArea(
        child: MaxWidthContent(
          horizontalPadding: 0,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24),
            child: UserAgreementContent(),
          ),
        ),
      ),
    );
  }
}
