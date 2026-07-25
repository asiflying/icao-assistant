import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client.dart';
import '../../widgets/shared/responsive_layout.dart';

/// 意见反馈页面
///
/// 提供邮箱和反馈内容输入表单，提交到服务端 POST /api/feedback。
/// 成功后显示感谢信息并返回上一页。
class FeedbackPage extends ConsumerStatefulWidget {
  const FeedbackPage({super.key});

  @override
  ConsumerState<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends ConsumerState<FeedbackPage> {
  /// 邮箱输入控制器
  final TextEditingController _emailController = TextEditingController();

  /// 反馈内容输入控制器
  final TextEditingController _contentController = TextEditingController();

  /// 是否正在提交中
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  /// 提交反馈
  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final content = _contentController.text.trim();

    // 校验邮箱非空
    if (email.isEmpty) {
      _showSnackBar('请输入邮箱地址');
      return;
    }

    // 校验邮箱基本格式（包含 @）
    if (!email.contains('@')) {
      _showSnackBar('请输入有效的邮箱地址');
      return;
    }

    // 校验内容非空
    if (content.isEmpty) {
      _showSnackBar('请输入反馈内容');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final apiClient = ref.read(apiClientProvider);
      final success = await apiClient.submitFeedback(email, content);

      if (!mounted) return;

      if (success) {
        // 显示感谢信息并返回
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('感谢您的反馈！'),
            duration: Duration(seconds: 2),
          ),
        );
        context.pop();
      } else {
        _showSnackBar('提交失败，请稍后重试');
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('提交失败，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  /// 显示 SnackBar 提示
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('意见反馈'),
      ),
      // 桌面端窗口拉大时约束内容最大宽度并居中，避免表单铺满超宽屏
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 邮箱输入
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: '邮箱地址 *',
                  hintText: '请输入您的邮箱，方便我们回复',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email),
                ),
                enabled: !_isSubmitting,
              ),
              const SizedBox(height: 16),

              // 反馈内容输入
              TextField(
                controller: _contentController,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '反馈内容 *',
                  hintText: '请输入您的意见或建议...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.feedback),
                  alignLabelWithHint: true,
                ),
                enabled: !_isSubmitting,
              ),
              const SizedBox(height: 24),

              // 提交按钮
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        '提交反馈',
                        style: TextStyle(fontSize: 16),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
