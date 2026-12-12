import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// How long the app may be out of sight before it asks for the phone's
/// unlock again.
enum LockDelay {
  /// Every time the app is left.
  immediately(Duration.zero),
  oneMinute(Duration(minutes: 1)),
  fiveMinutes(Duration(minutes: 5));

  const LockDelay(this.duration);

  final Duration duration;
}

/// Light or dark: follow the phone, or always one of them.
enum ThemeChoice { phone, light, dark }

/// Settings of this app on this phone (not of a panel).
class AppSettings {
  const AppSettings({
    this.appLock = false,
    this.lockAfter = LockDelay.immediately,
    this.language,
    this.panelDefaultLanguage,
    this.theme = ThemeChoice.phone,
  });

  factory AppSettings.fromJson(Map<String, Object?> json) {
    final delay = json['lockAfter'];
    final language = json['language'];
    final panelDefault = json['panelDefaultLanguage'];
    final theme = json['theme'];
    return AppSettings(
      appLock: json['appLock'] == true,
      lockAfter: LockDelay.values.firstWhere(
        (d) => d.name == delay,
        orElse: () => LockDelay.immediately,
      ),
      language: language is String && language.isNotEmpty ? language : null,
      panelDefaultLanguage: panelDefault is String && panelDefault.isNotEmpty
          ? panelDefault
          : null,
      theme: ThemeChoice.values.firstWhere(
        (t) => t.name == theme,
        orElse: () => ThemeChoice.phone,
      ),
    );
  }

  /// The phone's unlock is required to open the app.
  final bool appLock;
  final LockDelay lockAfter;

  /// Chosen language tag, or null to follow the phone.
  final String? language;

  /// The language the last signed-in panel named as its default.
  final String? panelDefaultLanguage;

  /// Light or dark; follows the phone unless one was chosen.
  final ThemeChoice theme;

  static const Object _keep = Object();

  AppSettings copyWith({
    bool? appLock,
    LockDelay? lockAfter,
    Object? language = _keep,
    Object? panelDefaultLanguage = _keep,
    ThemeChoice? theme,
  }) => AppSettings(
    appLock: appLock ?? this.appLock,
    lockAfter: lockAfter ?? this.lockAfter,
    language: identical(language, _keep) ? this.language : language as String?,
    panelDefaultLanguage: identical(panelDefaultLanguage, _keep)
        ? this.panelDefaultLanguage
        : panelDefaultLanguage as String?,
    theme: theme ?? this.theme,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'appLock': appLock,
    'lockAfter': lockAfter.name,
    'language': language,
    'panelDefaultLanguage': panelDefaultLanguage,
    'theme': theme.name,
  };
}

/// Keeps [AppSettings] in `settings.json` in app-private storage.
class AppSettingsStore {
  AppSettingsStore({this._root});

  final Directory? _root;

  Future<File> _file() async {
    final base = _root ?? await getApplicationSupportDirectory();
    await base.create(recursive: true);
    return File(p.join(base.path, 'settings.json'));
  }

  /// The stored settings. Defaults when there is no file; when the file is
  /// there but cannot be read or understood, app lock stays ON (fail closed)
  /// and the rest is default, so damage never opens a locked app.
  Future<AppSettings> read() async {
    final File file;
    try {
      file = await _file();
      if (!await file.exists()) return const AppSettings();
    } on Object {
      return const AppSettings();
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<Object?, Object?>) {
        return const AppSettings(appLock: true);
      }
      return AppSettings.fromJson(decoded.cast());
    } on Object {
      return const AppSettings(appLock: true);
    }
  }

  Future<void> _pending = Future<void>.value();
  int _writes = 0;

  /// Writes one after the other (a write waits for the one before it), each
  /// through its own temporary file, so two saves never share a file.
  Future<void> write(AppSettings settings) {
    final run = _pending.then((_) => _writeNow(settings));
    // The chain goes on after a failure; the caller still sees the error.
    _pending = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _writeNow(AppSettings settings) async {
    final target = await _file();
    final tmp = File('${target.path}.${_writes++}.tmp');
    try {
      await tmp.writeAsString(jsonEncode(settings.toJson()), flush: true);
      await tmp.rename(target.path);
    } on Object {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }
}
