import 'package:flutter/widgets.dart';

import '../../core/i18n/i18n.dart';
import '../../core/i18n/language_catalog.dart';
import '../../core/storage/app_settings.dart';

/// The settings of this app on this phone, and the languages it carries.
/// Every change is kept at once in app-private storage.
class AppSettingsController extends ChangeNotifier {
  AppSettingsController({required this._store});

  final AppSettingsStore _store;

  AppSettings _settings = const AppSettings();
  List<LanguageInfo> _languages = const [
    LanguageInfo(tag: referenceLanguage, nativeName: 'English'),
  ];
  bool _disposed = false;

  AppSettings get settings => _settings;

  /// Packs the app carries, English first.
  List<LanguageInfo> get languages => _languages;

  Future<void> load(List<LanguageInfo> languages) async {
    _languages = languages;
    _settings = await _store.read();
    _notify();
  }

  /// The language tag in use: the chosen one when the app carries it, else
  /// the phone's (when carried), else the panel's default, else English.
  String effectiveLanguage(List<String> phoneLanguages) {
    final chosen = _settings.language;
    if (chosen != null && _languages.any((l) => l.tag == chosen)) return chosen;
    return phoneLanguage(phoneLanguages);
  }

  /// The language the app would use if it followed the phone.
  String phoneLanguage(List<String> phoneLanguages) => chooseLanguage(
    phoneLanguages: phoneLanguages,
    panelLanguages: [for (final l in _languages) l.tag],
    panelDefault: _settings.panelDefaultLanguage,
  );

  /// The name of [tag] in its own language.
  String nameOf(String tag) {
    for (final l in _languages) {
      if (l.tag == tag) return l.nativeName;
    }
    return tag;
  }

  Future<void> setAppLock(bool on) => _save(_settings.copyWith(appLock: on));

  Future<void> setLockAfter(LockDelay delay) =>
      _save(_settings.copyWith(lockAfter: delay));

  /// [tag] null follows the phone.
  Future<void> setLanguage(String? tag) =>
      _save(_settings.copyWith(language: tag));

  /// Light or dark, kept on this phone.
  Future<void> setTheme(ThemeChoice theme) =>
      _save(_settings.copyWith(theme: theme));

  /// The brightness the app draws in, given the phone's [phone] brightness.
  Brightness brightnessFor(Brightness phone) => switch (_settings.theme) {
    ThemeChoice.phone => phone,
    ThemeChoice.light => Brightness.light,
    ThemeChoice.dark => Brightness.dark,
  };

  Future<void> setPanelDefaultLanguage(String? tag) async {
    if (tag == _settings.panelDefaultLanguage) return;
    await _save(_settings.copyWith(panelDefaultLanguage: tag));
  }

  Future<void> _save(AppSettings next) async {
    _settings = next;
    _notify();
    try {
      await _store.write(next);
    } on Object {
      // The choice holds until the app closes; the disk refused it.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Gives the [AppSettingsController] to the tree.
class AppSettingsScope extends InheritedNotifier<AppSettingsController> {
  const AppSettingsScope({
    required AppSettingsController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static AppSettingsController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AppSettingsScope>();
    assert(scope != null, 'no AppSettingsScope above this widget');
    return scope!.notifier!;
  }

  static AppSettingsController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppSettingsScope>();
    assert(scope != null, 'no AppSettingsScope above this widget');
    return scope!.notifier!;
  }
}
