/// Picks the language of the app (spec 047, research R11): the phone language
/// when the panel lists it, else the panel default, else `en`.
///
/// [phoneLanguages] is the phone's preferred languages in order (BCP 47 tags
/// such as `fr-CA`), [panelLanguages] the `languages` of `/mobile/v1/meta` and
/// [panelDefault] its `defaultLanguage`. The result is one of the listed tags,
/// or [referenceLanguage].
String chooseLanguage({
  required List<String> phoneLanguages,
  required List<String> panelLanguages,
  String? panelDefault,
}) {
  for (final phone in phoneLanguages) {
    final match = _matchListed(phone, panelLanguages);
    if (match != null) {
      return match;
    }
  }
  if (panelDefault != null && panelDefault.isNotEmpty) {
    final match = _matchListed(panelDefault, panelLanguages);
    if (match != null) {
      return match;
    }
    if (panelLanguages.isEmpty) {
      return panelDefault;
    }
  }
  return referenceLanguage;
}

/// The reference language every pack falls back to.
const String referenceLanguage = 'en';

/// Language tags to try for [tag], most specific first: `pt-BR` gives
/// `pt-BR`, `pt`.
List<String> languageFallbacks(String tag) {
  final parts = tag.replaceAll('_', '-').split('-');
  return [for (var n = parts.length; n >= 1; n--) parts.take(n).join('-')];
}

/// The entry of [listed] that serves [tag]: the same tag, else the same base
/// language (the phone says `fr-CA`, the panel lists `fr`), else null.
String? _matchListed(String tag, List<String> listed) {
  final wanted = tag.replaceAll('_', '-').toLowerCase();
  for (final candidate in listed) {
    if (candidate.toLowerCase() == wanted) {
      return candidate;
    }
  }
  final base = wanted.split('-').first;
  for (final candidate in listed) {
    if (candidate.toLowerCase() == base) {
      return candidate;
    }
  }
  return null;
}
