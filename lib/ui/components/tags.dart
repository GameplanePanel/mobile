import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';

/// Colour family of a [GpTag] and of a status dot.
enum GpTone { neutral, accent, success, warning, danger, sleep }

(Color, Color) _toneColors(GpColors c, GpTone tone) => switch (tone) {
  GpTone.neutral => (c.defaultFill, c.muted),
  GpTone.accent => (c.accentSoft, c.accentSoftForeground),
  GpTone.success => (c.successSoft, c.successSoftForeground),
  GpTone.warning => (c.warningSoft, c.warningSoftForeground),
  GpTone.danger => (c.dangerSoft, c.dangerSoftForeground),
  GpTone.sleep => (c.sleepSoft, c.sleep),
};

/// Small pill with a word ("Pending", "Admin", "Update"): 28 high.
class GpTag extends StatelessWidget {
  const GpTag({required this.label, this.tone = GpTone.neutral, super.key});

  final String label;
  final GpTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _toneColors(context.colors, tone);
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: GpText.chip.copyWith(color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Rounded tile at the start of a list row: an icon, or initials.
class GpLeadingTile extends StatelessWidget {
  const GpLeadingTile({
    this.icon,
    this.initials,
    this.tone = GpTone.neutral,
    this.size = 44,
    super.key,
  });

  final GpIcons? icon;
  final String? initials;
  final GpTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = tone == GpTone.neutral
        ? (c.defaultSoft, c.defaultSoftForeground)
        : _toneColors(c, tone);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: icon != null
            ? GpIcon(icon!, color: fg, size: size / 2)
            : Text(
                initials ?? '',
                style: GpText.bannerTitle.copyWith(color: fg),
              ),
      ),
    );
  }
}

/// A small coloured dot (state of a row, a timeline point).
class GpDot extends StatelessWidget {
  const GpDot({required this.tone, this.size = 10, super.key});

  final GpTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = switch (tone) {
      GpTone.neutral => c.muted,
      GpTone.accent => c.accent,
      GpTone.success => c.success,
      GpTone.warning => c.warning,
      GpTone.danger => c.danger,
      GpTone.sleep => c.sleep,
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
