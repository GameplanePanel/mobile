import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'button.dart';
import 'icons.dart';
import 'pressable.dart';
import 'scaffold.dart';

/// "Floating action button": an accent pill with an icon and a label.
class GpFab extends StatelessWidget {
  const GpFab({
    required this.label,
    required this.onPressed,
    this.icon = GpIcons.plus,
    super.key,
  });

  final String label;
  final GpIcons icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpPressable(
      label: label,
      onPressed: onPressed,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: c.accent,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: c.scrim,
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GpIcon(icon, color: c.accentForeground, size: 22),
            const SizedBox(width: 10),
            Text(
              label,
              style: GpText.button.copyWith(color: c.accentForeground),
            ),
          ],
        ),
      ),
    );
  }
}

/// A text button in the accent (or danger) colour: "Remove", "Add label".
class GpTextButton extends StatelessWidget {
  const GpTextButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.danger = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final GpIcons? icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = danger ? c.dangerSoftForeground : c.accentSoftForeground;
    return GpPressable(
      label: label,
      onPressed: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.4 : 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                GpIcon(icon!, color: fg, size: 18),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: GpText.bodySmall.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Discard / Save changes" bar of a settings section: both disabled until
/// something changed; Save shows a spinner while it runs.
class GpSaveBar extends StatelessWidget {
  const GpSaveBar({
    required this.dirty,
    required this.busy,
    required this.onDiscard,
    required this.onSave,
    this.saveLabel,
    super.key,
  });

  final bool dirty;
  final bool busy;
  final VoidCallback onDiscard;

  /// Null keeps Save disabled even when [dirty] (a field is invalid).
  final VoidCallback? onSave;
  final String? saveLabel;

  @override
  Widget build(BuildContext context) => GpActionBar(
    separator: true,
    children: [
      GpButton(
        label: context.t('mobile.common.discard'),
        kind: GpButtonKind.secondary,
        onPressed: dirty && !busy ? onDiscard : null,
      ),
      GpButton(
        label: saveLabel ?? context.t('mobile.common.save_changes'),
        busy: busy,
        onPressed: dirty ? onSave : null,
      ),
    ],
  );
}
