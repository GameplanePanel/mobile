import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'button.dart';
import 'icons.dart';
import 'pressable.dart';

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
