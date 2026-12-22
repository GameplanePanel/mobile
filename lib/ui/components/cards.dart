import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'button.dart';
import 'feedback.dart';
import 'icons.dart';
import 'tags.dart';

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
