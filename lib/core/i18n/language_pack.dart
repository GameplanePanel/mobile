import 'dart:convert';

import 'icu_format.dart';
import 'icu_parser.dart';

/// One language pack: the `app.json` of a language in the pack format of
/// Gameplane's `i18n/` (`{ "<id>": { "defaultMessage", "description" } }`).
///
/// A message that does not parse as the ICU subset is dropped on load, as the
/// Gameplane catalog does, so a lookup falls back to the next language.
class LanguagePack {
  const LanguagePack._(this.tag, this._messages);

  /// Reads [json], the text of an `app.json`, for the language [tag].
  /// Throws [FormatException] when the file is not a pack: a top level that is
  /// not an object, an entry that is not an object, an unknown entry key, or
  /// an entry with no `defaultMessage`.
  factory LanguagePack.parse(String tag, String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException catch (e) {
      throw FormatException('pack $tag: ${e.message}');
    }
    if (decoded is! Map<String, Object?>) {
      throw FormatException('pack $tag: top level must be a JSON object');
    }
    final messages = <String, List<IcuNode>>{};
    for (final MapEntry(:key, :value) in decoded.entries) {
      if (value is! Map<String, Object?>) {
        throw FormatException('pack $tag: entry "$key" is not an object');
      }
      for (final field in value.keys) {
        if (!_entryKeys.contains(field)) {
          throw FormatException(
            'pack $tag: entry "$key" has unknown key $field',
          );
        }
      }
      final text = value['defaultMessage'];
      if (text is! String || text.isEmpty) {
        throw FormatException('pack $tag: entry "$key" has no defaultMessage');
      }
      try {
        messages[key] = parseIcu(text);
      } on IcuSyntaxError {
        continue; // an invalid translation is never shown
      }
    }
    return LanguagePack._(tag, messages);
  }

  static const Set<String> _entryKeys = {
    'defaultMessage',
    'description',
    'sourceHash',
  };

  /// Language tag of the pack, for example `en` or `fr`.
  final String tag;

  final Map<String, List<IcuNode>> _messages;

  /// Ids of the usable messages.
  Iterable<String> get ids => _messages.keys;

  /// Whether the pack has a usable message [id].
  bool contains(String id) => _messages.containsKey(id);

  /// The message [id] rendered with [args], or null when the pack has none.
  String? format(String id, [Map<String, Object?> args = const {}]) {
    final message = _messages[id];
    return message == null ? null : formatIcu(message, tag, args);
  }
}
