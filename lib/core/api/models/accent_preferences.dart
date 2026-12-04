import 'json_object.dart';

/// The accent colours of the user's preferences, the only part of
/// `GET /users/me/preferences` the app reads. Mirrors `userPreferencesDTO` in
/// `api/internal/handlers/users.go` (`UserThemePreferences` in
/// `web/src/types.ts`); everything else (custom CSS, surface colour,
/// language, appearance mode) is ignored.
class AccentPreferences {
  const AccentPreferences({
    required this.themeType,
    required this.presetId,
    this.customAccent,
    this.installedAccentLight,
    this.installedAccentDark,
  });

  factory AccentPreferences.fromJson(JsonObject json) {
    final tokens = json.optObject('installedTheme')?.optObject('tokens');
    return AccentPreferences(
      themeType: json.string('themeType'),
      presetId: json.string('presetId'),
      customAccent: json.optObject('customColors')?.optString('accent'),
      installedAccentLight: tokens?.optObject('light')?.optString('accent'),
      installedAccentDark: tokens?.optObject('dark')?.optString('accent'),
    );
  }

  /// `preset`, `custom_colors` or `installed`.
  final String themeType;

  /// `pink` or `legacy` while [themeType] is `preset`.
  final String presetId;

  /// `customColors.accent` (`#RRGGBB`), kept by the panel even when another
  /// theme type is active.
  final String? customAccent;

  /// The `accent` token of the installed theme, per mode; only present when
  /// [themeType] is `installed`.
  final String? installedAccentLight;
  final String? installedAccentDark;
}
