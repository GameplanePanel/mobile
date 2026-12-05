import 'dart:ui' show Brightness, Color;

/// Colour tokens of the app, one set per mode. The values are the
/// "Gameplane colours" variables of `mobile.fig` (modes Dark and Light),
/// which come from the dashboard theme (`web/src/styles/globals.css` in
/// Gameplane).
class GpColors {
  const GpColors({
    required this.brightness,
    required this.background,
    required this.foreground,
    required this.surface,
    required this.surfaceSecondary,
    required this.overlay,
    required this.accent,
    required this.accentForeground,
    required this.accentSoft,
    required this.accentSoftForeground,
    required this.defaultFill,
    required this.defaultForeground,
    required this.defaultSoft,
    required this.defaultSoftForeground,
    required this.success,
    required this.successSoft,
    required this.successSoftForeground,
    required this.warning,
    required this.warningSoft,
    required this.warningSoftForeground,
    required this.danger,
    required this.dangerSoft,
    required this.dangerSoftForeground,
    required this.sleep,
    required this.sleepSoft,
    required this.muted,
    required this.border,
    required this.separator,
    required this.fieldBackground,
    required this.fieldBorder,
    required this.fieldPlaceholder,
    required this.fieldForeground,
    required this.scrim,
  });

  static GpColors of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const GpColors dark = GpColors(
    brightness: Brightness.dark,
    background: Color(0xFF121114),
    foreground: Color(0xFFF5F3F7),
    surface: Color(0xFF1C1A20),
    surfaceSecondary: Color(0xFF17151A),
    overlay: Color(0xFF201E24),
    accent: Color(0xFFFF4FA3),
    accentForeground: Color(0xFFFFFFFF),
    accentSoft: Color(0xFF331525),
    accentSoftForeground: Color(0xFFFF8AC4),
    defaultFill: Color(0xFF232128),
    defaultForeground: Color(0xFFEDE9F0),
    defaultSoft: Color(0xFF331525),
    defaultSoftForeground: Color(0xFFFF8AC4),
    success: Color(0xFF21C45D),
    successSoft: Color(0xFF0B2211),
    successSoftForeground: Color(0xFF42BD66),
    warning: Color(0xFFF59F0A),
    warningSoft: Color(0xFF331F05),
    warningSoftForeground: Color(0xFFF6AD4C),
    danger: Color(0xFFE0304F),
    dangerSoft: Color(0xFF2E1317),
    dangerSoftForeground: Color(0xFFF87171),
    sleep: Color(0xFFA78BFA),
    sleepSoft: Color(0xFF282337),
    muted: Color(0xFF9E98A6),
    border: Color(0xFF2C2932),
    separator: Color(0xFF232227),
    fieldBackground: Color(0xFF17151A),
    fieldBorder: Color(0xFF2C2932),
    fieldPlaceholder: Color(0xFF7B7584),
    fieldForeground: Color(0xFFFCFCFC),
    scrim: Color(0x99000000),
  );

  static const GpColors light = GpColors(
    brightness: Brightness.light,
    background: Color(0xFFFFFFFF),
    foreground: Color(0xFF2A0F1E),
    surface: Color(0xFFFFF7FB),
    surfaceSecondary: Color(0xFFF8DDE9),
    overlay: Color(0xFFFFF7FB),
    accent: Color(0xFFDB2777),
    accentForeground: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFFFFFFF),
    accentSoftForeground: Color(0xFFBE185D),
    defaultFill: Color(0xFFF6DCE7),
    defaultForeground: Color(0xFF2A0F1E),
    defaultSoft: Color(0xFFF6DCE7),
    defaultSoftForeground: Color(0xFF9D3A63),
    success: Color(0xFF21C45D),
    successSoft: Color(0xFFE0FAE4),
    successSoftForeground: Color(0xFF006924),
    warning: Color(0xFFF59F0A),
    warningSoft: Color(0xFFFEF3C7),
    warningSoftForeground: Color(0xFF92400E),
    danger: Color(0xFFDC2828),
    dangerSoft: Color(0xFFFEE2E2),
    dangerSoftForeground: Color(0xFFEF4444),
    sleep: Color(0xFF7C3AED),
    sleepSoft: Color(0xFFEBE1FC),
    muted: Color(0xFF6E5262),
    border: Color(0xFFEFC3D6),
    separator: Color(0xFFEFC3D6),
    fieldBackground: Color(0xFFFFFFFF),
    fieldBorder: Color(0xFFEFC3D6),
    fieldPlaceholder: Color(0xFF8A6C7B),
    fieldForeground: Color(0xFF2A0F1E),
    scrim: Color(0x662A0F1E),
  );

  /// These colours with another accent: the accent token and the tokens
  /// derived from it (text on it, the soft tints). The rest is unchanged.
  /// The soft tints are the accent mixed into the background.
  GpColors withAccent(Color accent) {
    final dark = brightness == Brightness.dark;
    final onAccent = accent.computeLuminance() > 0.6
        ? const Color(0xFF1A0A12)
        : const Color(0xFFFFFFFF);
    final soft = Color.lerp(background, accent, dark ? 0.18 : 0.14)!;
    final softText = Color.lerp(
      accent,
      dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
      dark ? 0.35 : 0.25,
    )!;
    return GpColors(
      brightness: brightness,
      background: background,
      foreground: foreground,
      surface: surface,
      surfaceSecondary: surfaceSecondary,
      overlay: overlay,
      accent: accent,
      accentForeground: onAccent,
      accentSoft: dark ? soft : accentSoft,
      accentSoftForeground: softText,
      defaultFill: defaultFill,
      defaultForeground: defaultForeground,
      defaultSoft: soft,
      defaultSoftForeground: softText,
      success: success,
      successSoft: successSoft,
      successSoftForeground: successSoftForeground,
      warning: warning,
      warningSoft: warningSoft,
      warningSoftForeground: warningSoftForeground,
      danger: danger,
      dangerSoft: dangerSoft,
      dangerSoftForeground: dangerSoftForeground,
      sleep: sleep,
      sleepSoft: sleepSoft,
      muted: muted,
      border: border,
      separator: separator,
      fieldBackground: fieldBackground,
      fieldBorder: fieldBorder,
      fieldPlaceholder: fieldPlaceholder,
      fieldForeground: fieldForeground,
      scrim: scrim,
    );
  }

  /// Two sets are equal when they have the same mode and accent: the other
  /// tokens follow from those two.
  @override
  bool operator ==(Object other) =>
      other is GpColors &&
      other.brightness == brightness &&
      other.accent == accent;

  @override
  int get hashCode => Object.hash(brightness, accent);

  final Brightness brightness;
  final Color background;
  final Color foreground;
  final Color surface;
  final Color surfaceSecondary;
  final Color overlay;
  final Color accent;
  final Color accentForeground;
  final Color accentSoft;
  final Color accentSoftForeground;

  /// The `default` token (neutral fill of secondary buttons and chips).
  final Color defaultFill;
  final Color defaultForeground;
  final Color defaultSoft;
  final Color defaultSoftForeground;
  final Color success;
  final Color successSoft;
  final Color successSoftForeground;
  final Color warning;
  final Color warningSoft;
  final Color warningSoftForeground;
  final Color danger;
  final Color dangerSoft;
  final Color dangerSoftForeground;
  final Color sleep;
  final Color sleepSoft;
  final Color muted;
  final Color border;
  final Color separator;
  final Color fieldBackground;
  final Color fieldBorder;
  final Color fieldPlaceholder;
  final Color fieldForeground;
  final Color scrim;
}
