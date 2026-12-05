import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import 'app_settings_controller.dart';
import 'settings_page.dart';

/// The phone's preferred languages as BCP 47 tags, most wanted first.
List<String> phoneLanguageTags() => [
  for (final l in WidgetsBinding.instance.platformDispatcher.locales)
    l.toLanguageTag(),
];

/// Language (FR-023): "Same as the phone" and one row per language the app
/// carries.
class LanguagePage extends StatelessWidget {
  const LanguagePage({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final chosen = settings.settings.language;
    final followPhone =
        chosen == null || !settings.languages.any((l) => l.tag == chosen);
    final phone = settings.phoneLanguage(phoneLanguageTags());
    return SettingsPage(
      title: context.t('mobile.settings.language.title'),
      embedded: embedded,
      children: [
        GpGroup(
          children: [
            GpRow(
              title: context.t('mobile.language.phone'),
              subtitle: settings.nameOf(phone),
              checked: followPhone,
              onPressed: () => unawaited(settings.setLanguage(null)),
            ),
            for (final language in settings.languages)
              GpRow(
                title: language.nativeName,
                checked: !followPhone && chosen == language.tag,
                onPressed: () => unawaited(settings.setLanguage(language.tag)),
              ),
          ],
        ),
        SettingsNote(context.t('mobile.language.note')),
      ],
    );
  }
}
