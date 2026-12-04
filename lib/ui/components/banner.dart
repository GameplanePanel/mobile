import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';

/// Kind of [GpBanner] ("Banner" component).
enum GpBannerKind { error, warning, info }

/// Message box: radius 14, padding 14/16, icon 20, title 15 semibold and an
/// optional body 14. Read out as a live region so screen readers announce
/// it when it appears.
class GpBanner extends StatelessWidget {
  const GpBanner({
    required this.kind,
    required this.title,
    this.body,
    this.icon,
    super.key,
  });

  final GpBannerKind kind;
  final String title;
  final String? body;

  /// Replaces the kind's icon (the offline banner uses [GpIcons.offline]).
  final GpIcons? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg, defaultIcon, stroke, iconColor, bodyColor) = switch (kind) {
      GpBannerKind.error => (
        c.dangerSoft,
        c.dangerSoftForeground,
        GpIcons.alert,
        c.danger,
        c.dangerSoftForeground,
        c.dangerSoftForeground,
      ),
      GpBannerKind.warning => (
        c.warningSoft,
        c.warningSoftForeground,
        GpIcons.alert,
        c.warning,
        c.warningSoftForeground,
        c.warningSoftForeground,
      ),
      GpBannerKind.info => (
        c.surface,
        c.foreground,
        GpIcons.info,
        c.border,
        c.accentSoftForeground,
        c.muted,
      ),
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: stroke),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GpIcon(icon ?? defaultIcon, color: iconColor, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: GpText.bannerTitle.copyWith(color: fg)),
                  if (body != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      body!,
                      style: GpText.caption.copyWith(color: bodyColor),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
