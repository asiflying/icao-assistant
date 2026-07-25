import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// 底部导航主框架
///
/// 窄屏（宽度 < 600）使用 Material 3 NavigationBar 实现三个 Tab 切换；
/// 宽屏（宽度 >= 600，如 Windows 桌面端）改用左侧竖向导航栏，
/// 符合桌面端导航习惯。
///
/// 三个 Tab：
/// - 一言
/// - 听音频
/// - 设置
///
/// 接收 [StatefulNavigationShell] 控制各 Tab 的显示和状态保持。
class HomePage extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const HomePage({super.key, required this.navigationShell});

  /// Tab 切换处理（保持原有导航逻辑不变）
  void _onTabTapped(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  /// 构建宽屏左侧竖向导航栏。
  ///
  /// Flutter 的 [NavigationRail] 内部不支持 [MainAxisAlignment.spaceEvenly]，
  /// 因此此处自定义实现，使用 [Column] + [Expanded] 让三个导航项在可用高度内
  /// 严格均分、竖向等间距分散排列，外观尽量贴近 Material 3 NavigationRail。
  Widget _buildWideRail(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final railTheme = NavigationRailTheme.of(context);

    // 背景色优先使用 NavigationRailTheme，否则回退到 surfaceContainer，
    // 以便与默认 NavigationRail 外观保持一致。
    final backgroundColor =
        railTheme.backgroundColor ?? colorScheme.surfaceContainer;

    final selectedLabelStyle =
        railTheme.selectedLabelTextStyle ?? Theme.of(context).textTheme.labelSmall;
    final unselectedLabelStyle =
        railTheme.unselectedLabelTextStyle ?? Theme.of(context).textTheme.labelSmall;

    // 三个导航项的数据（图标、选中图标、标签）——与窄屏保持一致。
    const items = <_RailItem>[
      _RailItem(
        icon: Icons.format_quote_outlined,
        selectedIcon: Icons.format_quote,
        label: '一言',
      ),
      _RailItem(
        icon: Icons.headphones_outlined,
        selectedIcon: Icons.headphones,
        label: '听音频',
      ),
      _RailItem(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        label: '设置',
      ),
    ];

    return Container(
      width: 80,
      color: backgroundColor,
      child: Column(
        // spaceEvenly 表达等间距意图；配合下方 Expanded 使三项严格均分高度。
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (int i = 0; i < items.length; i++)
            Expanded(
              child: _RailDestination(
                item: items[i],
                selected: i == navigationShell.currentIndex,
                selectedColor: colorScheme.onSecondaryContainer,
                unselectedColor: colorScheme.onSurfaceVariant,
                selectedBackgroundColor: colorScheme.secondaryContainer,
                selectedLabelStyle: selectedLabelStyle,
                unselectedLabelStyle: unselectedLabelStyle,
                onTap: () => _onTabTapped(i),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 根据可用宽度在底部 NavigationBar 与左侧竖向导航栏之间切换
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600) {
          return Scaffold(
            body: Row(
              children: [
                _buildWideRail(context),
                const VerticalDivider(thickness: 1, width: 1),
                Expanded(child: navigationShell),
              ],
            ),
          );
        }

        return Scaffold(
          body: navigationShell,
          bottomNavigationBar: NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _onTabTapped,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.format_quote_outlined),
                selectedIcon: Icon(Icons.format_quote),
                label: '一言',
              ),
              NavigationDestination(
                icon: Icon(Icons.headphones_outlined),
                selectedIcon: Icon(Icons.headphones),
                label: '听音频',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: '设置',
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 单个左侧导航项的展示数据。
class _RailItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _RailItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

/// 自定义左侧竖向导航项。
///
/// 选中项使用 [selectedBackgroundColor] 圆角矩形背景 + [selectedColor] 图标/文字，
/// 未选中项无背景、使用 [unselectedColor]；下方纵向排列图标与标签。
/// 点击区域为带水波纹的 [Material] + [InkWell]。
class _RailDestination extends StatelessWidget {
  final _RailItem item;
  final bool selected;
  final Color selectedColor;
  final Color unselectedColor;
  final Color selectedBackgroundColor;
  final TextStyle? selectedLabelStyle;
  final TextStyle? unselectedLabelStyle;
  final VoidCallback onTap;

  const _RailDestination({
    required this.item,
    required this.selected,
    required this.selectedColor,
    required this.unselectedColor,
    required this.selectedBackgroundColor,
    required this.selectedLabelStyle,
    required this.unselectedLabelStyle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final contentColor = selected ? selectedColor : unselectedColor;
    final labelStyle = (selected ? selectedLabelStyle : unselectedLabelStyle)
        ?.copyWith(color: contentColor);

    return Center(
      child: Material(
        // 未选中时背景透明，露出外层 Container 的导航栏背景。
        color: selected ? selectedBackgroundColor : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 64),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? item.selectedIcon : item.icon,
                  color: contentColor,
                ),
                const SizedBox(height: 4),
                Text(item.label, style: labelStyle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
