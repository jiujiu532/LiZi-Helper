import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'lizi_motion.dart';
import 'paper_icons.dart';

class PaperDockItem {
  const PaperDockItem({
    required this.glyph,
    required this.label,
  });

  final PaperGlyph glyph;
  final String label;
}

/// 底部胶囊栏。高度仅一条，不拦截页面其它点击。
class PaperDock extends StatelessWidget {
  const PaperDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<PaperDockItem> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final n = items.length;
    const itemW = 58.0;
    final width = itemW * n + 16;
    final barW = width.clamp(0.0, MediaQuery.sizeOf(context).width - 32);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottom + LiziTheme.dockBottomGap),
      child: Center(
        child: SizedBox(
          width: barW,
          height: LiziTheme.dockHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: dark ? LiziTheme.darkCream : LiziTheme.milk,
              borderRadius: BorderRadius.circular(LiziTheme.radiusDock),
              border: Border.all(color: scheme.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.28 : 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: _DockButton(
                      item: items[i],
                      selected: i == selectedIndex,
                      onTap: () => onSelected(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final PaperDockItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.onSurface : scheme.onSurfaceVariant;
    return PressScale(
      child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PaperGlyphIcon(
              glyph: item.glyph,
              color: color,
              selected: selected,
              size: 20,
            ),
            const SizedBox(height: 1),
            Text(
              item.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                height: 1.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
