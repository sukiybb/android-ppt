import 'package:flutter/material.dart';

import 'glass.dart';

/// 毛玻璃底部导航栏（Glass Bottom Bar）：
/// 3 个 Tab —— 背词 / 词库 / 错题，选中项带半透明药丸高亮。
class GlassBottomBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;

  const GlassBottomBar({super.key, required this.index, required this.onTap});

  static const List<({IconData icon, String label})> _items = [
    (icon: Icons.record_voice_over_outlined, label: '背词'),
    (icon: Icons.menu_book_outlined, label: '词库'),
    (icon: Icons.error_outline, label: '错题'),
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return GlassSurface(
      borderRadius: const BorderRadius.all(Radius.circular(28)),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (int i = 0; i < _items.length; i++)
                Expanded(
                  child: _BarItem(
                    item: _items[i],
                    selected: index == i,
                    color: scheme.primary,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  final ({IconData icon, String label}) item;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _BarItem({
    required this.item,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color fg = selected ? color : scheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            decoration: BoxDecoration(
              color: selected
                  ? color.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(item.icon, size: 24, color: fg),
          ),
          const SizedBox(height: 3),
          Text(
            item.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
