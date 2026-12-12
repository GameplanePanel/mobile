import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/app_settings.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import 'app_settings_controller.dart';
import 'settings_page.dart';

/// Appearance (FR-024): light, dark or follow the phone (kept on this
/// phone); the accent colour comes from the user's preferences on the panel.
class AppearancePage extends StatelessWidget {
  const AppearancePage({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final settings = AppSettingsScope.of(context);
    final chosen = settings.settings.theme;
    Widget tile(ThemeChoice choice, String label) => Flexible(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 102),
        child: _ModeTile(
          choice: choice,
          selected: chosen == choice,
          label: label,
          onPressed: () => unawaited(settings.setTheme(choice)),
        ),
      ),
    );
    return SettingsPage(
      title: context.t('mobile.settings.appearance.title'),
      embedded: embedded,
      children: [
        GpSectionLabel(context.t('mobile.appearance.mode.title')),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tile(
                ThemeChoice.phone,
                context.t('mobile.appearance.mode.phone'),
              ),
              const SizedBox(width: 16),
              tile(
                ThemeChoice.light,
                context.t('mobile.appearance.mode.light'),
              ),
              const SizedBox(width: 16),
              tile(ThemeChoice.dark, context.t('mobile.appearance.mode.dark')),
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

/// A small drawing of a screen in light, dark, or half of each (follow
/// the phone); the chosen one has an accent border. Tapping it chooses it.
class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.choice,
    required this.selected,
    required this.label,
    required this.onPressed,
  });

  final ThemeChoice choice;
  final bool selected;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(14);
    final Widget sample = switch (choice) {
      ThemeChoice.light => _Sample(
        mode: GpColors.light,
        accent: _accent(c, GpColors.light),
      ),
      ThemeChoice.dark => _Sample(
        mode: GpColors.dark,
        accent: _accent(c, GpColors.dark),
      ),
      ThemeChoice.phone => Stack(
        fit: StackFit.expand,
        children: [
          _Sample(mode: GpColors.light, accent: _accent(c, GpColors.light)),
          ClipRect(
            clipper: const _RightHalf(),
            child: _Sample(
              mode: GpColors.dark,
              accent: _accent(c, GpColors.dark),
            ),
          ),
        ],
      ),
    };
    return Semantics(
      selected: selected,
      child: GpPressable(
        label: label,
        onPressed: onPressed,
        child: Column(
          children: [
            Container(
              height: 104,
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: selected ? c.accent : c.border,
                  width: selected ? 2 : 1,
                ),
              ),
              child: ClipRRect(borderRadius: radius, child: sample),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: GpText.caption.copyWith(
                color: selected ? c.foreground : c.muted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Accent of a sample bar: the app's accent when the sample is the mode
  /// in use, else the default accent of that mode.
  static Color _accent(GpColors current, GpColors mode) =>
      current.brightness == mode.brightness ? current.accent : mode.accent;
}

/// Clips to the right half of the child.
class _RightHalf extends CustomClipper<Rect> {
  const _RightHalf();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height);

  @override
  bool shouldReclip(_RightHalf oldClipper) => false;
}

/// The drawing of a screen in [mode]: a title bar, two cards and an accent
/// button.
class _Sample extends StatelessWidget {
  const _Sample({required this.mode, required this.accent});

  final GpColors mode;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    color: mode.background,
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
  );
}
