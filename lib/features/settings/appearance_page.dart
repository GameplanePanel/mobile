import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import 'settings_page.dart';

/// Appearance (FR-024): light or dark follows the phone; the accent colour
/// comes from the user's preferences on the panel.
class AppearancePage extends StatelessWidget {
  const AppearancePage({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = c.brightness == Brightness.dark;
    return SettingsPage(
      title: context.t('mobile.settings.appearance.title'),
      embedded: embedded,
      children: [
        GpSectionLabel(context.t('mobile.appearance.mode.title')),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: _ModeTile(
                    light: true,
                    selected: !dark,
                    label: context.t('mobile.appearance.mode.light'),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: _ModeTile(
                    light: false,
                    selected: dark,
                    label: context.t('mobile.appearance.mode.dark'),
                  ),
                ),
              ),
            ],
          ),
        ),
        SettingsNote(context.t('mobile.appearance.mode.note')),
        const SizedBox(height: 14),
        GpSectionLabel(context.t('mobile.appearance.accent.title')),
        Semantics(
          container: true,
          label: context.t('mobile.appearance.accent.label'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(GpSpace.cardRadius),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                for (final color in [
                  c.accent,
                  c.sleep,
                  c.success,
                  c.warning,
                  c.danger,
                ]) ...[GpSwatch(color: color), const SizedBox(width: 12)],
                Expanded(
                  child: Text(
                    context.t('mobile.appearance.accent.from_panel'),
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        GpNoticeCard(
          icon: GpIcons.monitor,
          title: context.t('mobile.settings.dashboard.title'),
          body: context.t('mobile.appearance.dashboard.body'),
        ),
      ],
    );
  }
}

/// A small drawing of a screen in light or dark; the one in use has an
/// accent border. It shows the current mode and cannot be tapped (the app
/// follows the phone).
class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.light,
    required this.selected,
    required this.label,
  });

  final bool light;
  final bool selected;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mode = light ? GpColors.light : GpColors.dark;
    // Accent of the sample bar: the app's accent for this mode.
    final accent = selected ? c.accent : mode.accent;
    return Semantics(
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            height: 104,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: mode.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? c.accent : c.border,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 64,
                  height: 10,
                  decoration: BoxDecoration(
                    color: mode.foreground,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < 2; i++) ...[
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: mode.surface,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: mode.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Container(
                  width: 52,
                  height: 12,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: GpText.caption.copyWith(
              color: selected ? c.foreground : c.muted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
