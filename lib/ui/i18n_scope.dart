import 'package:flutter/widgets.dart';

import '../core/i18n/translator.dart';

/// Gives the [Translator] of the app to the tree. Widgets show text only
/// through message ids of `l10n/<tag>/app.json`.
class I18nScope extends InheritedWidget {
  const I18nScope({required this.translator, required super.child, super.key});

  final Translator translator;

  static Translator of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<I18nScope>();
    assert(scope != null, 'no I18nScope above this widget');
    return scope!.translator;
  }

  @override
  bool updateShouldNotify(I18nScope oldWidget) =>
      oldWidget.translator != translator;
}

extension I18nContext on BuildContext {
  /// The message [id] with [args] in the app language.
  String t(String id, [Map<String, Object?> args = const {}]) =>
      I18nScope.of(this).text(id, args: args);
}
