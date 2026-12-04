import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'language_choice.dart';
import 'language_pack.dart';

/// Looks messages up in the packs of the chosen language and falls back along
/// `pt-BR`, `pt`, then English, then the caller's own text.
class Translator {
  /// Builds a translator from already loaded packs; [reference] is the
  /// English pack.
  Translator({
    required this.language,
    required Map<String, LanguagePack> packs,
    required LanguagePack reference,
  }) : _packs = packs,
       _reference = reference;

  /// Loads the packs of [language] (and the English reference) from the
  /// `l10n/<tag>/app.json` assets. A language with no asset is skipped, so an
  /// unknown tag gives English.
  static Future<Translator> load(String language, {AssetBundle? bundle}) async {
    final source = bundle ?? rootBundle;
    final reference = LanguagePack.parse(
      referenceLanguage,
      await source.loadString(_assetPath(referenceLanguage)),
    );
    final packs = <String, LanguagePack>{};
    for (final tag in languageFallbacks(language)) {
      if (tag == referenceLanguage) {
        continue;
      }
      try {
        packs[tag] = LanguagePack.parse(
          tag,
          await source.loadString(_assetPath(tag)),
        );
      } on FlutterError {
        continue; // no pack shipped for this tag
      }
    }
    return Translator(language: language, packs: packs, reference: reference);
  }

  static String _assetPath(String tag) => 'l10n/$tag/app.json';

  /// The language tag asked for.
  final String language;

  final Map<String, LanguagePack> _packs;
  final LanguagePack _reference;

  /// The message [id] in the chosen language, with [args]; [fallback] (the
  /// English text a panel sent, if any) when no pack has it; else [id].
  String text(
    String id, {
    Map<String, Object?> args = const {},
    String? fallback,
  }) {
    for (final tag in languageFallbacks(language)) {
      final text = _packs[tag]?.format(id, args);
      if (text != null) {
        return text;
      }
    }
    return _reference.format(id, args) ?? fallback ?? id;
  }
}
