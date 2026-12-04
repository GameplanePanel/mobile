import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';

/// Kind of [GpButton] (component "Button" of `mobile.fig`).
enum GpButtonKind { primary, secondary, danger }

/// Full-width action button: 52 high, radius 14, label 16 semibold. A null
/// [onPressed] shows the Disabled state (40 % opacity). While [busy] a
/// spinner replaces the label and taps are ignored.
class GpButton extends StatelessWidget {
  const GpButton({
    required this.label,
    required this.onPressed,
    this.kind = GpButtonKind.primary,
    this.busy = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final GpButtonKind kind;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (fill, fg, stroke) = switch (kind) {
      GpButtonKind.primary => (c.accent, c.accentForeground, null),
      GpButtonKind.secondary => (c.defaultFill, c.defaultForeground, c.border),
      GpButtonKind.danger => (c.danger, c.accentForeground, null),
    };
    final enabled = onPressed != null;
    return GpPressable(
      label: label,
      onPressed: busy ? null : onPressed,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          constraints: const BoxConstraints(minHeight: GpSpace.buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(GpSpace.buttonRadius),
            border: stroke == null ? null : Border.all(color: stroke),
          ),
          child: busy
              ? GpSpin(child: GpIcon(GpIcons.refresh, color: fg, size: 20))
              : Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.button.copyWith(color: fg),
                ),
        ),
      ),
    );
  }
}

/// Icon button with a 48 × 48 touch target ("Icon button" component).
class GpIconButton extends StatelessWidget {
  const GpIconButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
    super.key,
  });

  final GpIcons icon;
  final String label;
  final VoidCallback? onPressed;

  /// Icon colour; foreground when null.
  final Color? color;

  @override
  Widget build(BuildContext context) => GpPressable(
    label: label,
    onPressed: onPressed,
    pressedOpacity: 0.5,
    child: Opacity(
      opacity: onPressed == null ? 0.4 : 1,
      child: SizedBox.square(
        dimension: GpSpace.iconButton,
        child: Center(
          child: GpIcon(icon, color: color ?? context.colors.foreground),
        ),
      ),
    ),
  );
}
