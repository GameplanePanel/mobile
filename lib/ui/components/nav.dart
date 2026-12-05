import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';
import 'settings.dart';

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

  static const double width = 96;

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
      padding: EdgeInsets.fromLTRB(4, pad.top + 8, 4, pad.bottom + 24),
      child: Column(
        children: [
          const GpAppMark(size: 44),
          const SizedBox(height: 40),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 24),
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

  static const double _pad = 8;

  TextStyle _style(GpColors c, bool selectedTab) => GpText.bodySmall.copyWith(
    color: selectedTab ? c.foreground : c.muted,
    fontWeight: selectedTab ? FontWeight.w600 : FontWeight.w400,
  );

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
          padding: const EdgeInsets.symmetric(horizontal: _pad),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 13),
              Text(labels[i], maxLines: 1, style: _style(c, selectedTab)),
              const SizedBox(height: 10),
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

  /// Width the labels need side by side, each with its padding.
  double _needed(BuildContext context) {
    final c = context.colors;
    final scaler = MediaQuery.textScalerOf(context);
    var total = 0.0;
    for (var i = 0; i < labels.length; i++) {
      final painter = TextPainter(
        text: TextSpan(text: labels[i], style: _style(c, true)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      total += painter.width + 2 * _pad + 8;
      painter.dispose();
    }
    return total;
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
          final spread = _needed(context) <= box.maxWidth;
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
        color: c.defaultFill,
        borderRadius: BorderRadius.circular(12),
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
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? c.background : null,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: GpText.bodySmall.copyWith(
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
      constraints: const BoxConstraints(minHeight: 36),
      decoration: BoxDecoration(
        color: active ? c.defaultSoft : c.surface,
        borderRadius: BorderRadius.circular(18),
        border: active ? null : Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GpPressable(
            label: label,
            onPressed: onPressed,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                14,
                8,
                active ? 0 : 10,
                8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: GpText.bodySmall.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (!active) ...[
                    const SizedBox(width: 6),
                    GpIcon(GpIcons.chevronDown, color: c.muted, size: 16),
                  ],
                ],
              ),
            ),
          ),
          if (active)
            GpPressable(
              label: clearLabel,
              onPressed: onClear,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(6, 8, 10, 8),
                child: GpIcon(GpIcons.close, color: fg, size: 16),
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
