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

/// Settings of this app on this phone (not of a panel).
class AppSettings {
  const AppSettings({
    this.appLock = false,
    this.lockAfter = LockDelay.immediately,
    this.language,
    this.panelDefaultLanguage,
  });

  factory AppSettings.fromJson(Map<String, Object?> json) {
    final delay = json['lockAfter'];
    final language = json['language'];
    final panelDefault = json['panelDefaultLanguage'];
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
    );
  }

  /// The phone's unlock is required to open the app.
  final bool appLock;
  final LockDelay lockAfter;

  /// Chosen language tag, or null to follow the phone.
  final String? language;

  /// The language the last signed-in panel named as its default.
  final String? panelDefaultLanguage;

  static const Object _keep = Object();

  AppSettings copyWith({
    bool? appLock,
    LockDelay? lockAfter,
    Object? language = _keep,
    Object? panelDefaultLanguage = _keep,
  }) => AppSettings(
    appLock: appLock ?? this.appLock,
    lockAfter: lockAfter ?? this.lockAfter,
    language: identical(language, _keep) ? this.language : language as String?,
    panelDefaultLanguage: identical(panelDefaultLanguage, _keep)
        ? this.panelDefaultLanguage
        : panelDefaultLanguage as String?,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'appLock': appLock,
    'lockAfter': lockAfter.name,
    'language': language,
    'panelDefaultLanguage': panelDefaultLanguage,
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

  /// The stored settings; defaults when the file is missing or unreadable.
  Future<AppSettings> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const AppSettings();
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<Object?, Object?>) return const AppSettings();
      return AppSettings.fromJson(decoded.cast());
    } on Object {
      return const AppSettings();
    }
  }

  Future<void> write(AppSettings settings) async {
    final target = await _file();
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(settings.toJson()), flush: true);
    await tmp.rename(target.path);
  }
}
