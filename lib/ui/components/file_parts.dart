import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'button.dart';
import 'feedback.dart';
import 'icons.dart';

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
