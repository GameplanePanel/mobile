import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'feedback.dart';
import 'icons.dart';
import 'pressable.dart';

/// "Meter": a label, a value on the right and a bar under them.
class GpMeter extends StatelessWidget {
  const GpMeter({
    required this.label,
    required this.value,
    required this.fraction,
    super.key,
  });

  final String label;
  final String value;

  /// 0 to 1; null shows an empty track.
  final double? fraction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = fraction;
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: GpText.body.copyWith(color: c.foreground),
                ),
              ),
              Text(value, style: GpText.caption.copyWith(color: c.muted)),
            ],
          ),
          const SizedBox(height: 10),
          if (f == null)
            Container(
              height: 6,
              decoration: BoxDecoration(
                color: c.defaultFill,
                borderRadius: BorderRadius.circular(3),
              ),
            )
          else
            GpGauge(fraction: f.clamp(0, 1), color: gaugeColor(c, f)),
        ],
      ),
    );
  }
}

/// "Metric tile": a label, a large value and a muted line, in a card.
class GpMetricTile extends StatelessWidget {
  const GpMetricTile({
    required this.label,
    required this.value,
    this.sub,
    this.icon,
    this.onPressed,
    this.loading = false,
    super.key,
  });

  final String label;
  final String value;
  final String? sub;
  final GpIcons? icon;
  final VoidCallback? onPressed;

  /// Shows skeleton bars instead of the value.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final card = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                GpIcon(icon!, color: c.muted, size: 18),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.caption.copyWith(color: c.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (loading) ...[
            const GpSkeleton(height: 26, width: 56),
            const SizedBox(height: 10),
            const GpSkeleton(height: 10, width: 90),
          ] else ...[
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GpText.serverName.copyWith(color: c.foreground),
            ),
            if (sub != null) ...[
              const SizedBox(height: 6),
              Text(
                sub!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GpText.small.copyWith(color: c.muted),
              ),
            ],
          ],
        ],
      ),
    );
    if (onPressed == null) {
      return Semantics(
        container: true,
        label: '$label: $value. ${sub ?? ''}',
        excludeSemantics: true,
        child: card,
      );
    }
    return GpPressable(
      label: '$label: $value. ${sub ?? ''}',
      onPressed: onPressed,
      child: card,
    );
  }
}

/// Two widgets side by side with a 12 gap, each half the width.
class GpPair extends StatelessWidget {
  const GpPair({required this.start, required this.end, super.key});

  final Widget start;
  final Widget end;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: start),
        const SizedBox(width: 12),
        Expanded(child: end),
      ],
    ),
  );
}

/// "Wizard steps": "Step 2 of 5 · Version" and one bar per step.
class GpWizardSteps extends StatelessWidget {
  const GpWizardSteps({
    required this.count,
    required this.current,
    required this.label,
    super.key,
  });

  final int count;

  /// From 0.
  final int current;

  /// Name of the current step.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: context.t('mobile.wizard.step_of', {
        'n': current + 1,
        'total': count,
        'name': label,
      }),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= current ? c.accent : c.defaultFill,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            context.t('mobile.wizard.step_of', {
              'n': current + 1,
              'total': count,
              'name': label,
            }),
            style: GpText.chip.copyWith(color: c.muted),
          ),
        ],
      ),
    );
  }
}
