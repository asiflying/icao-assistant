import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/shared/responsive_layout.dart';
import 'report_data.dart';
import 'widgets/report_slide.dart';

/// 二级界面：阶段备考学习报告
///
/// 横向 [PageView] 逐屏展示（≥6 屏；无数据时单屏兜底），
/// 底部页码指示 + 「完成」返回。全部数据由本地统计派生，无网络请求。
class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key});

  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = ref.watch(reportSlidesProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('阶段备考学习报告'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: '关闭',
          onPressed: () => context.pop(),
        ),
      ),
      body: MaxWidthContent(
        horizontalPadding: 0,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: slides.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) {
                  final slide = slides[index];
                  return ReportSlide(
                    eyebrow: slide.eyebrow,
                    headline: slide.headline,
                    title: slide.title,
                    caption: slide.caption,
                  );
                },
              ),
            ),
            // 页码指示：当前页拉长，其余为圆点
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var index = 0; index < slides.length; index++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: index == _index ? 16 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: index == _index
                            ? colorScheme.primary
                            : colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: _index == 0
                        ? null
                        : () => _controller.previousPage(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            ),
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('上一屏'),
                  ),
                  const Spacer(),
                  if (_index < slides.length - 1)
                    TextButton.icon(
                      onPressed: () => _controller.nextPage(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      ),
                      icon: const Icon(Icons.chevron_right),
                      label: const Text('下一屏'),
                    ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => context.pop(),
                    child: const Text('完成'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
