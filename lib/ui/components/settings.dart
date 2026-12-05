import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';

/// Rounded card that holds [children] one under the other, with a 1 px line
/// between them inset by the card padding ("Settings group").
class GpGroup extends StatelessWidget {
  const GpGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(height: 1, color: c.separator),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// "Settings row": an optional icon, a title with an optional second line,
/// a muted [value], and a chevron or a check at the end. A null [onPressed]
/// shows a plain row.
class GpRow extends StatelessWidget {
  const GpRow({
    required this.title,
    this.icon,
    this.subtitle,
    this.value,
    this.chevron = false,
    this.checked = false,
    this.selected = false,
    this.color,
    this.trailing,
    this.semanticsLabel,
    this.onPressed,
    super.key,
  });

  final String title;
  final GpIcons? icon;
  final String? subtitle;
  final String? value;
  final bool chevron;

  /// Shows an accent check at the end (a chosen option).
  final bool checked;

  /// Accent border around the row (the open page on a wide screen).
  final bool selected;

  /// Colour of icon and title; foreground when null (Sign out is red).
  final Color? color;
  final Widget? trailing;
  final String? semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? c.foreground;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: selected
          ? BoxDecoration(
              border: Border.all(color: c.accent, width: 2),
              borderRadius: BorderRadius.circular(GpSpace.cardRadius),
            )
          : null,
      child: Row(
        children: [
          if (icon != null) ...[
            GpIcon(icon!, color: fg),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GpText.rowTitle.copyWith(color: fg)),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: GpText.body.copyWith(color: c.muted),
              ),
            ),
          ],
          ?trailing,
          if (checked) ...[
            const SizedBox(width: 12),
            GpIcon(GpIcons.check, color: c.accent),
          ],
          if (chevron) ...[
            const SizedBox(width: 12),
            Transform.flip(
              flipX: rtl,
              child: GpIcon(GpIcons.chevronRight, color: c.muted, size: 20),
            ),
          ],
        ],
      ),
    );
    if (onPressed == null) return Semantics(container: true, child: row);
    return GpPressable(
      label: semanticsLabel ?? title,
      onPressed: onPressed,
      excludeChildSemantics: false,
      child: row,
    );
  }
}

/// Small muted heading above a group.
class GpSectionLabel extends StatelessWidget {
  const GpSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 14),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: GpText.chip.copyWith(
          color: context.colors.muted,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// "Switch" component: a 52 × 32 track and a 26 knob. Off is a neutral
/// track, on the accent colour. A null [onChanged] disables it.
class GpSwitch extends StatelessWidget {
  const GpSwitch({
    required this.value,
    required this.onChanged,
    required this.label,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Read out by screen readers.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      onTap: enabled ? () => onChanged!(!value) : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: SizedBox(
          width: 52,
          height: 48,
          child: Center(
            child: Opacity(
              opacity: enabled || value ? 1 : 0.5,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 52,
                height: 32,
                padding: const EdgeInsets.all(3),
                alignment: value
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                decoration: BoxDecoration(
                  color: value ? c.accent : c.defaultFill,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: value ? c.accent : c.border),
                ),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: value ? c.accentForeground : c.muted,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round tile with the initials of an account.
class GpAvatar extends StatelessWidget {
  const GpAvatar({required this.initials, this.size = 48, super.key});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.defaultSoft, shape: BoxShape.circle),
        child: Text(
          initials,
          style: GpText.rowTitle.copyWith(color: c.defaultSoftForeground),
        ),
      ),
    );
  }
}

/// Round colour sample.
class GpSwatch extends StatelessWidget {
  const GpSwatch({required this.color, this.size = 28, super.key});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// "App mark": the Gameplane sign in a rounded square, drawn with paths.
class GpAppMark extends StatelessWidget {
  const GpAppMark({this.size = 96, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _AppMarkPainter(context.colors)),
    ),
  );
}

class _AppMarkPainter extends CustomPainter {
  const _AppMarkPainter(this.colors);

  final GpColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = colors;
    final tile = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, s, s),
      Radius.circular(s * 0.25),
    );
    canvas.drawRRect(tile, Paint()..color = c.surfaceSecondary);
    canvas.drawRRect(
      tile.deflate(0.5),
      Paint()
        ..color = c.border
        ..style = PaintingStyle.stroke,
    );
    // Sign on a 190 grid (the design's 2x export), scaled into the tile.
    final k = s / 190 * 0.78;
    final ox = (s - 190 * k) / 2;
    final oy = (s - 190 * k) / 2;
    Offset p(double x, double y) => Offset(ox + x * k, oy + y * k);
    final left = Path()
      ..moveTo(p(95, 24).dx, p(95, 24).dy)
      ..lineTo(p(23, 104).dx, p(23, 104).dy)
      ..lineTo(p(50, 129).dx, p(50, 129).dy)
      ..lineTo(p(95, 112).dx, p(95, 112).dy)
      ..close();
    final right = Path()
      ..moveTo(p(95, 24).dx, p(95, 24).dy)
      ..lineTo(p(168, 104).dx, p(168, 104).dy)
      ..lineTo(p(140, 129).dx, p(140, 129).dy)
      ..lineTo(p(95, 112).dx, p(95, 112).dy)
      ..close();
    canvas.drawPath(left, Paint()..color = c.accent.withValues(alpha: 0.18));
    canvas.drawPath(right, Paint()..color = c.sleep.withValues(alpha: 0.18));
    final stroke = math.max(1.5, s / 48);
    canvas.drawPath(
      left,
      Paint()
        ..color = c.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      right,
      Paint()
        ..color = c.sleep
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round,
    );
    final gem = Path()
      ..moveTo(p(95, 70).dx, p(95, 70).dy)
      ..lineTo(p(106, 86).dx, p(106, 86).dy)
      ..lineTo(p(95, 102).dx, p(95, 102).dy)
      ..lineTo(p(84, 86).dx, p(84, 86).dy)
      ..close();
    canvas.drawPath(gem, Paint()..color = c.foreground);
    canvas.drawPath(
      gem,
      Paint()
        ..color = c.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_AppMarkPainter oldDelegate) =>
      oldDelegate.colors != colors;
}
