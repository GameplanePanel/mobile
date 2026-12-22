import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';
import 'settings.dart';

/// "Checkbox": a 24 box, accent and ticked when [value].
class GpCheckbox extends StatelessWidget {
  const GpCheckbox({
    required this.value,
    required this.onChanged,
    required this.label,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onChanged != null;
    return Semantics(
      checked: value,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: enabled ? () => onChanged!(!value) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: Opacity(
              opacity: enabled ? 1 : 0.5,
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value ? c.accent : c.fieldBackground,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: value ? c.accent : c.fieldBorder,
                    width: 2,
                  ),
                ),
                child: value
                    ? GpIcon(GpIcons.check, color: c.accentForeground, size: 16)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tick box with a title and an optional second line; the whole row
/// toggles it.
class GpCheckRow extends StatelessWidget {
  const GpCheckRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            GpCheckbox(value: value, onChanged: onChanged, label: title),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: GpText.body.copyWith(color: c.foreground)),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row with a title (and second line) and a switch at the end.
class GpSwitchRow extends StatelessWidget {
  const GpSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GpText.rowTitle.copyWith(color: c.foreground),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GpSwitch(value: value, onChanged: onChanged, label: title),
        ],
      ),
    );
  }
}

/// "Select field": looks like a text field, shows the chosen value and
/// opens a sheet with the choices.
class GpSelectField extends StatelessWidget {
  const GpSelectField({
    required this.label,
    required this.value,
    required this.onPressed,
    this.placeholder,
    this.helper,
    this.error,
    super.key,
  });

  final String label;

  /// The chosen value's text; [placeholder] shows when null.
  final String? value;
  final String? placeholder;
  final String? helper;
  final String? error;

  /// Null disables the field.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value;
    final help = error ?? helper;
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: GpText.label.copyWith(color: c.foreground)),
          const SizedBox(height: 8),
          GpPressable(
            label: '$label: ${v ?? placeholder ?? ''}',
            onPressed: onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: GpSpace.fieldHeight),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: c.fieldBackground,
                borderRadius: BorderRadius.circular(GpSpace.fieldRadius),
                border: Border.all(
                  color: error != null ? c.danger : c.fieldBorder,
                  width: error != null ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      v ?? placeholder ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GpText.body.copyWith(
                        color: v == null ? c.fieldPlaceholder : c.foreground,
                      ),
                    ),
                  ),
                  GpIcon(GpIcons.chevronDown, color: c.muted, size: 20),
                ],
              ),
            ),
          ),
          if (help != null) ...[
            const SizedBox(height: 8),
            Text(
              help,
              style: GpText.small.copyWith(
                color: error != null ? c.dangerSoftForeground : c.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
