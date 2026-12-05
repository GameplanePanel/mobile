import 'dart:ui' show Brightness;

import '../../core/api/models/accent_preferences.dart';

/// The accent colour the user's panel preferences ask for, as ARGB values:
/// `[light, dark]`, or an empty list for the app's own pink.
///
/// `preset` `legacy` is the dashboard's orange; `custom_colors` is the
/// user's own accent. An installed marketplace theme does not apply to the
/// app (FR-024), so it keeps the default.
List<int> accentColorsFor(AccentPreferences prefs) {
  switch (prefs.themeType) {
    case 'preset' when prefs.presetId == 'legacy':
      return const [0xFFEA580C, 0xFFF97316];
    case 'custom_colors':
      final custom = parseHexColor(prefs.customAccent);
      return custom == null ? const [] : [custom, custom];
  }
  return const [];
}

/// `#RRGGBB` as an opaque ARGB value, or null.
int? parseHexColor(String? text) {
  if (text == null) return null;
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(text.trim());
  if (m == null) return null;
  return 0xFF000000 | int.parse(m.group(1)!, radix: 16);
}

/// The accent of [colors] (`[light, dark]` or empty) for [brightness], or
/// null for the default.
int? accentForBrightness(List<int> colors, Brightness brightness) {
  if (colors.length < 2) return null;
  return brightness == Brightness.dark ? colors[1] : colors[0];
}
