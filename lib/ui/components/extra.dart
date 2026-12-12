import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/security/secret_clipboard.dart';
import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'button.dart';
import 'feedback.dart';
import 'icons.dart';
import 'pressable.dart';
import 'scaffold.dart';
import 'settings.dart';
import 'sheet.dart';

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

/// Shows a sheet with [title] and [options]; completes with the chosen
/// value, null when dismissed. Long lists scroll.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<GpOption<T>> options,
  String? body,
}) => showGpSheet<T>(
  context,
  builder: (context) => GpScrollSheet(
    title: title,
    body: body,
    children: [GpOptionList<T>(options: options)],
  ),
);

/// A bottom sheet with a title, an optional text and [children] that
/// scroll when they do not fit, then optional [actions] that stay at the
/// bottom.
class GpScrollSheet extends StatelessWidget {
  const GpScrollSheet({
    required this.title,
    required this.children,
    this.body,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String? body;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: GpSheetFrame(
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: GpText.sheetTitle.copyWith(color: c.foreground),
            ),
          ),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(body!, style: GpText.bodySmall.copyWith(color: c.muted)),
          ],
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
          for (final a in actions) ...[const SizedBox(height: 12), a],
        ],
      ),
    );
  }
}

/// "Code block": monospace text on a soft fill, with an optional Copy
/// button.
class GpCodeBlock extends StatelessWidget {
  const GpCodeBlock({
    required this.text,
    this.copyLabel,
    this.onCopied,
    this.sensitive = false,
    super.key,
  });

  final String text;

  /// A secret: copied as one ([SecretClipboard]), cleared after a minute.
  final bool sensitive;

  /// Label of the copy button; no button when null.
  final String? copyLabel;
  final VoidCallback? onCopied;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      decoration: BoxDecoration(
        color: c.surfaceSecondary,
        borderRadius: BorderRadius.circular(GpSpace.fieldRadius),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                text,
                style: GpText.mono.copyWith(color: c.foreground, fontSize: 14),
              ),
            ),
          ),
          if (copyLabel != null)
            GpIconButton(
              icon: GpIcons.copy,
              label: copyLabel!,
              onPressed: () {
                unawaited(
                  sensitive
                      ? SecretClipboard.copy(text)
                      : Clipboard.setData(ClipboardData(text: text)),
                );
                onCopied?.call();
              },
            ),
        ],
      ),
    );
  }
}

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

/// "List row": a leading tile, a title with up to two muted lines, an
/// optional tag, and a ⋮ button or a chevron. Rows sit in a `GpGroup`.
class GpListRow extends StatelessWidget {
  const GpListRow({
    required this.title,
    this.subtitle,
    this.subtitleMaxLines,
    this.detail,
    this.leading,
    this.tag,
    this.trailing,
    this.chevron = false,
    this.mono = false,
    this.selected = false,
    this.onPressed,
    this.onMore,
    this.moreLabel,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Lines of [subtitle] shown before it ends with "…"; null shows all.
  final int? subtitleMaxLines;

  /// A third line.
  final String? detail;
  final Widget? leading;
  final Widget? tag;
  final Widget? trailing;
  final bool chevron;

  /// The title is an address or a path (monospace).
  final bool mono;

  /// The row of the page open beside the list (wide layout).
  final bool selected;
  final VoidCallback? onPressed;
  final VoidCallback? onMore;
  final String? moreLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final body = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        12,
        onMore == null ? 16 : 0,
        12,
      ),
      decoration: selected
          ? BoxDecoration(
              border: Border.all(color: c.accent, width: 2),
              borderRadius: BorderRadius.circular(GpSpace.cardRadius),
            )
          : null,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style:
                      (mono
                              ? GpText.mono.copyWith(fontSize: 15)
                              : GpText.rowTitle)
                          .copyWith(color: c.foreground),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: subtitleMaxLines,
                    overflow: subtitleMaxLines == null
                        ? null
                        : TextOverflow.ellipsis,
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
                ],
                if (detail != null && detail!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(detail!, style: GpText.small.copyWith(color: c.muted)),
                ],
              ],
            ),
          ),
          if (tag != null) ...[const SizedBox(width: 10), tag!],
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          if (chevron) ...[
            const SizedBox(width: 10),
            Transform.flip(
              flipX: rtl,
              child: GpIcon(GpIcons.chevronRight, color: c.muted, size: 20),
            ),
          ],
        ],
      ),
    );
    final row = onPressed == null
        ? Semantics(container: true, child: body)
        : GpPressable(
            label: [title, ?subtitle, ?detail].join('. '),
            onPressed: onPressed,
            excludeChildSemantics: false,
            child: body,
          );
    if (onMore == null) return row;
    return Row(
      children: [
        Expanded(child: row),
        GpIconButton(
          icon: GpIcons.more,
          label: moreLabel ?? title,
          onPressed: onMore,
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

/// A card: surface colour, border and radius around [child].
class GpCard extends StatelessWidget {
  const GpCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: borderColor ?? c.border),
      ),
      child: child,
    );
  }
}

/// A label and its value on one line of a details card ("Size  1.2 GB").
class GpInfoRow extends StatelessWidget {
  const GpInfoRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.onCopy,
    this.copyLabel,
    super.key,
  });

  final String label;
  final String value;
  final bool mono;
  final VoidCallback? onCopy;
  final String? copyLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          onCopy == null ? 14 : 2,
          onCopy == null ? 16 : 4,
          onCopy == null ? 14 : 2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: onCopy == null ? 0 : 12),
              child: Text(label, style: GpText.body.copyWith(color: c.muted)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: onCopy == null ? 0 : 12),
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style:
                      (mono ? GpText.mono.copyWith(fontSize: 14) : GpText.body)
                          .copyWith(color: c.foreground),
                ),
              ),
            ),
            if (onCopy != null)
              GpIconButton(
                icon: GpIcons.copy,
                label: copyLabel ?? label,
                onPressed: onCopy,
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

/// "List row skeleton": a card of grey rows while a list loads.
class GpListSkeleton extends StatelessWidget {
  const GpListSkeleton({this.rows = 4, super.key});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: context.t('mobile.common.loading'),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            for (var i = 0; i < rows; i++)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    GpSkeleton(height: 44, width: 44, radius: 12),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GpSkeleton(height: 14, width: 150),
                          SizedBox(height: 8),
                          GpSkeleton(height: 10, width: 100),
                        ],
                      ),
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

/// "Path bar": the folder shown, in monospace, with a button to go up.
class GpPathBar extends StatelessWidget {
  const GpPathBar({required this.path, this.onUp, this.upLabel, super.key});

  final String path;
  final VoidCallback? onUp;
  final String? upLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
      decoration: BoxDecoration(
        color: c.surfaceSecondary,
        borderRadius: BorderRadius.circular(GpSpace.fieldRadius),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          GpIcon(GpIcons.folder, color: c.muted, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GpText.mono.copyWith(color: c.foreground, fontSize: 14),
            ),
          ),
          if (onUp != null)
            GpIconButton(
              icon: GpIcons.arrowUp,
              label: upLabel ?? '..',
              onPressed: onUp,
            ),
        ],
      ),
    );
  }
}

/// "Upload row": a file name, its progress or its error, and a button to
/// cancel or retry.
class GpUploadRow extends StatelessWidget {
  const GpUploadRow({
    required this.name,
    required this.status,
    this.fraction,
    this.error = false,
    this.actionIcon,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String name;
  final String status;
  final double? fraction;
  final bool error;
  final GpIcons? actionIcon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 4, 10),
      child: Row(
        children: [
          GpIcon(
            error ? GpIcons.alert : GpIcons.file,
            color: error ? c.dangerSoftForeground : c.muted,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.bodySmall.copyWith(color: c.foreground),
                ),
                const SizedBox(height: 4),
                if (fraction != null && !error) ...[
                  GpGauge(fraction: fraction!.clamp(0, 1), color: c.accent),
                  const SizedBox(height: 4),
                ],
                Text(
                  status,
                  style: GpText.small.copyWith(
                    color: error ? c.dangerSoftForeground : c.muted,
                  ),
                ),
              ],
            ),
          ),
          if (onAction != null && actionIcon != null)
            GpIconButton(
              icon: actionIcon!,
              label: actionLabel ?? '',
              onPressed: onAction,
            ),
        ],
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

/// A card with a title ("Needs attention", "Recent backups") above its
/// rows; [trailing] sits at the end of the title line.
class GpSectionCard extends StatelessWidget {
  const GpSectionCard({
    required this.title,
    required this.children,
    this.trailing,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final end = trailing;
    return GpCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: GpText.rowTitle.copyWith(
                      color: c.foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              ?end,
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

/// One entry of a time line ("Recent activity"): a dot, a title and a
/// muted line, joined to the next entry by a thin line.
class GpTimelineRow extends StatelessWidget {
  const GpTimelineRow({
    required this.title,
    required this.subtitle,
    this.tone = GpTone.neutral,
    this.last = false,
    super.key,
  });

  final String title;
  final String subtitle;
  final GpTone tone;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 24,
              child: Column(
                children: [
                  const SizedBox(height: 6),
                  GpDot(tone: tone),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 1,
                        margin: const EdgeInsets.only(top: 4),
                        color: c.border,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GpText.body.copyWith(color: c.foreground),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
