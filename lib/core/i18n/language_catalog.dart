import 'dart:convert';

import 'package:flutter/services.dart' show AssetManifest, rootBundle;

/// A language pack carried by the app.
class LanguageInfo {
  const LanguageInfo({required this.tag, required this.nativeName});

  final String tag;

  /// The language in its own name (`Deutsch`), from the pack's `meta.json`.
  final String nativeName;
}

final RegExp _metaPath = RegExp(r'^l10n/([^/]+)/meta\.json$');

/// The packs bundled in the app (`l10n/<tag>/meta.json`), English first,
/// then by tag. The panel serves no pack list or pack file the app may read
/// (the dashboard bundles its packs at build time), so the languages offered
/// are the ones the app carries.
Future<List<LanguageInfo>> bundledLanguages() async {
  final found = <LanguageInfo>[];
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final asset in manifest.listAssets()) {
      final decoded = Uri.decodeFull(asset);
      final match = _metaPath.firstMatch(decoded);
      if (match == null) continue;
      final tag = match.group(1)!;
      var name = tag;
      try {
        final meta = jsonDecode(await rootBundle.loadString(decoded));
        if (meta is Map<String, Object?> && meta['nativeName'] is String) {
          name = meta['nativeName']! as String;
        }
      } on Object {
        // A damaged meta file still leaves the pack usable under its tag.
      }
      found.add(LanguageInfo(tag: tag, nativeName: name));
    }
  } on Object {
    // No manifest: only English remains.
  }
  if (!found.any((l) => l.tag == 'en')) {
    found.add(const LanguageInfo(tag: 'en', nativeName: 'English'));
  }
  found.sort((a, b) {
    if (a.tag == 'en') return -1;
    if (b.tag == 'en') return 1;
    return a.tag.compareTo(b.tag);
  });
  return found;
}
