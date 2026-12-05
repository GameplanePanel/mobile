import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import 'settings_page.dart';

/// The licence texts of one package, from Flutter's [LicenseRegistry].
class PackageLicence {
  PackageLicence({required this.name, required this.paragraphs});

  final String name;
  final List<LicenseParagraph> paragraphs;

  /// The licence's usual name, read from its text; empty when not known.
  /// Worked out once (when the licences load), never while building.
  late final String kind = _kindOf(paragraphs);

  static String _kindOf(List<LicenseParagraph> paragraphs) {
    final text = paragraphs.map((p) => p.text).join(' ').toLowerCase();
    if (text.contains('sil open font license')) {
      return 'SIL Open Font License 1.1';
    }
    if (text.contains('apache license')) return 'Apache 2.0';
    if (text.contains('mozilla public license')) return 'MPL 2.0';
    if (text.contains('permission is hereby granted, free of charge')) {
      return 'MIT';
    }
    if (text.contains('redistribution and use in source and binary forms')) {
      return text.contains('neither the name')
          ? 'BSD 3-Clause'
          : 'BSD 2-Clause';
    }
    if (text.contains('permission to use, copy, modify, and/or distribute')) {
      return 'ISC';
    }
    return '';
  }
}

/// Reads every licence the app carries, one entry per package, by name.
Future<List<PackageLicence>> loadLicences() async {
  final byPackage = <String, List<LicenseParagraph>>{};
  await for (final entry in LicenseRegistry.licenses) {
    final paragraphs = entry.paragraphs.toList();
    for (final package in entry.packages) {
      (byPackage[package] ??= <LicenseParagraph>[])
        ..addAll(paragraphs)
        ..add(const LicenseParagraph('', LicenseParagraph.centeredIndent));
    }
  }
  final names = byPackage.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final licences = <PackageLicence>[];
  for (final n in names) {
    final licence = PackageLicence(name: n, paragraphs: byPackage[n]!);
    // Read the kind here, off the build path, and let frames run between.
    if (licence.kind.isNotEmpty || licence.paragraphs.isNotEmpty) {
      licences.add(licence);
    }
    await Future<void>.delayed(Duration.zero);
  }
  return licences;
}

/// Open-source licences: one row per package (drawn with widgets, not a
/// stock licence page); a row opens the texts.
class LicencesPage extends StatefulWidget {
  const LicencesPage({super.key});

  @override
  State<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends State<LicencesPage> {
  List<PackageLicence>? _licences;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final list = await _safeLoad();
    if (mounted) setState(() => _licences = list);
  }

  static Future<List<PackageLicence>> _safeLoad() async {
    try {
      return await loadLicences();
    } on Object {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final licences = _licences;
    return SettingsPage(
      title: context.t('mobile.licences.title'),
      children: [
        if (licences == null)
          Text(
            context.t('mobile.licences.loading'),
            style: GpText.body.copyWith(color: c.muted),
          )
        else if (licences.isEmpty)
          Text(
            context.t('mobile.licences.none'),
            style: GpText.body.copyWith(color: c.muted),
          )
        else
          GpGroup(
            children: [
              for (final licence in licences)
                GpRow(
                  title: licence.name,
                  subtitle: licence.kind.isEmpty ? null : licence.kind,
                  chevron: true,
                  onPressed: () => unawaited(
                    pushScreen<void>(
                      context,
                      LicenceTextPage(licence: licence),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The licence texts of one package.
class LicenceTextPage extends StatelessWidget {
  const LicenceTextPage({required this.licence, super.key});

  final PackageLicence licence;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final paragraphs = licence.paragraphs;
    return SettingsPage.builder(
      title: licence.name,
      itemCount: paragraphs.length,
      itemBuilder: (context, i) {
        final p = paragraphs[i];
        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: p.indent > 0 ? 12.0 * p.indent : 0,
            bottom: 12,
          ),
          child: Text(
            p.text,
            textAlign: p.indent == LicenseParagraph.centeredIndent
                ? TextAlign.center
                : TextAlign.start,
            style: GpText.small.copyWith(color: c.muted),
          ),
        );
      },
    );
  }
}
