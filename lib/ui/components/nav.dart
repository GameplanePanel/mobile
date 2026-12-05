import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';

/// One destination of [GpBottomNav] and [GpNavRail].
class GpNavItem {
  const GpNavItem({required this.icon, required this.label});

  final GpIcons icon;
  final String label;
}

/// "Bottom navigation": three destinations, the selected one with an icon
/// pill and a bold label.
class GpBottomNav extends StatelessWidget {
  const GpBottomNav({
    required this.items,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<GpNavItem> items;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.separator)),
      ),
      padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + bottom),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: _NavButton(
                item: items[i],
                selected: i == selected,
                onPressed: () => onSelected(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onPressed,
  });

  final GpNavItem item;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      child: GpPressable(
        label: item.label,
        onPressed: onPressed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? c.accentSoft : null,
                borderRadius: BorderRadius.circular(16),
              ),
              child: GpIcon(
                item.icon,
                color: selected ? c.accentSoftForeground : c.muted,
                size: 24,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (selected ? GpText.chip : GpText.small).copyWith(
                color: selected ? c.foreground : c.muted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Navigation rail" of wide screens: the same destinations in a column.
class GpNavRail extends StatelessWidget {
  const GpNavRail({
    required this.items,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<GpNavItem> items;
  final int selected;
  final ValueChanged<int> onSelected;

  static const double width = 80;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pad = MediaQuery.paddingOf(context);
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.separator)),
      ),
      padding: EdgeInsets.fromLTRB(4, pad.top + 80, 4, pad.bottom + 12),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _NavButton(
              item: items[i],
              selected: i == selected,
              onPressed: () => onSelected(i),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Tab" row of the server screen: labels side by side (scrolling when
/// they do not fit), the selected one bold with a 3 px accent underline.
class GpTabs extends StatelessWidget {
  const GpTabs({
    required this.labels,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  static const double _slot = 84;

  Widget _tab(BuildContext context, int i, {required bool spread}) {
    final c = context.colors;
    final selectedTab = i == selected;
    final tab = Semantics(
      selected: selectedTab,
      child: GpPressable(
        label: labels[i],
        onPressed: () => onSelected(i),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 10),
              Text(
                labels[i],
                maxLines: 1,
                style: GpText.body.copyWith(
                  color: selectedTab ? c.foreground : c.muted,
                  fontWeight: selectedTab ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 3,
                width: 32,
                decoration: BoxDecoration(
                  color: selectedTab ? c.accent : null,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return spread ? Expanded(child: Center(child: tab)) : tab;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final spread = labels.length * _slot <= box.maxWidth;
          final row = Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                _tab(context, i, spread: spread),
            ],
          );
          return spread
              ? row
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: row,
                );
        },
      ),
    );
  }
}

/// "Segmented control": two or more choices in one pill; the selected one
/// has a raised dark fill.
class GpSegmented extends StatelessWidget {
  const GpSegmented({
    required this.labels,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                child: GpPressable(
                  label: labels[i],
                  onPressed: () => onSelected(i),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? c.background : null,
                      borderRadius: BorderRadius.circular(11),
                      border: i == selected
                          ? Border.all(color: c.border)
                          : null,
                    ),
                    child: Text(
                      labels[i],
                      style: GpText.rowTitle.copyWith(
                        color: i == selected ? c.foreground : c.muted,
                        fontWeight: i == selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Filter chip": a pill that opens a filter sheet. Inactive it shows the
/// filter name and a chevron; active it shows the chosen value and an X that
/// clears it.
class GpFilterChip extends StatelessWidget {
  const GpFilterChip({
    required this.label,
    required this.active,
    required this.onPressed,
    required this.onClear,
    required this.clearLabel,
    super.key,
  });

  final String label;
  final bool active;
  final VoidCallback onPressed;
  final VoidCallback onClear;
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = active ? c.accentSoftForeground : c.foreground;
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: active ? c.defaultSoft : c.fieldBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: active ? c.defaultSoft : c.fieldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GpPressable(
            label: label,
            onPressed: onPressed,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                16,
                0,
                active ? 4 : 12,
                0,
              ),
              child: SizedBox(
                height: 40,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: GpText.rowTitle.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (!active) ...[
                      const SizedBox(width: 6),
                      GpIcon(GpIcons.chevronDown, color: c.muted, size: 18),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (active)
            GpPressable(
              label: clearLabel,
              onPressed: onClear,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12, start: 4),
                child: SizedBox(
                  height: 40,
                  child: Center(
                    child: GpIcon(GpIcons.close, color: fg, size: 18),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Round 48 px icon button with a fill ("Send" of the console, pause of the
/// logs).
class GpRoundButton extends StatelessWidget {
  const GpRoundButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.filled = true,
    super.key,
  });

  final GpIcons icon;
  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpPressable(
      label: label,
      onPressed: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.4 : 1,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? c.accent : null,
          ),
          child: GpIcon(
            icon,
            color: filled ? c.accentForeground : c.foreground,
            size: 22,
          ),
        ),
      ),
    );
  }
}
