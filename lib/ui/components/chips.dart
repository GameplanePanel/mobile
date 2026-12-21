import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';

/// "Chip": a choice in a row of chips (category, sort, registry).
class GpChip extends StatelessWidget {
  const GpChip({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final GpIcons? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = selected ? c.accentSoftForeground : c.foreground;
    return Semantics(
      selected: selected,
      child: GpPressable(
        label: label,
        onPressed: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.surface,
            borderRadius: BorderRadius.circular(18),
            border: selected ? null : Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                GpIcon(icon!, color: fg, size: 16),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: GpText.bodySmall.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of chips that scrolls sideways.
class GpChipRow extends StatelessWidget {
  const GpChipRow({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              children[i],
            ],
          ],
        ),
      ),
    ),
  );
}
