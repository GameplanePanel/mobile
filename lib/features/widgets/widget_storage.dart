import 'dart:convert';
import 'dart:io';

import 'package:home_widget/home_widget.dart';

/// Names of the entries the Dart code and the native widget views share.
/// Android keeps them in the `HomeWidgetPreferences` shared preferences of
/// the app, iOS in the user defaults of the app group.
abstract final class WidgetKeys {
  /// The App Group shared by the app and the iOS widget extension.
  static const String appGroup = 'group.io.gameplane.gameplane';

  /// JSON: the panels a widget can show (`[{id, host}]`).
  static const String panels = 'gameplane_widget_panels';

  /// JSON: the texts of the widgets in the app language, see
  /// `widgetStrings`.
  static const String strings = 'gameplane_widget_strings';

  /// JSON: the snapshot of one panel.
  static String snapshot(String panelId) =>
      'gameplane_widget_snapshot_$panelId';

  /// JSON, Android only: what one widget shows (`{panelId, kind, cluster,
  /// namespace, name}`), written by the setup screen for an `appWidgetId`.
  static String config(int appWidgetId) =>
      'gameplane_widget_config_$appWidgetId';

  /// Classes of the Android widget providers: one server, and My servers.
  static const List<String> androidProviders = <String>[
    'io.gameplane.gameplane.GameplaneWidgetProvider',
    'io.gameplane.gameplane.GameplaneListWidgetProvider',
  ];

  /// WidgetKit kinds of the iOS widgets.
  static const List<String> iosKinds = <String>[
    'GameplaneServerWidget',
    'GameplaneServersWidget',
  ];
}

/// Where the snapshots live and how the platform is told to redraw. The
/// real one is [HomeWidgetStorage]; the interface keeps the sync code free
/// of the plugin.
abstract interface class WidgetStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);

  /// Asks the platform to redraw every widget of the app.
  Future<void> reload();

  /// How many widgets of the app are on the home screens.
  Future<int> installed();
}

/// [WidgetStorage] on the `home_widget` plugin (Apache-2.0, no Google Play
/// Services).
class HomeWidgetStorage implements WidgetStorage {
  HomeWidgetStorage();

  Future<void>? _ready;

  Future<void> _init() => _ready ??= Platform.isIOS
      ? HomeWidget.setAppGroupId(WidgetKeys.appGroup)
      : Future<void>.value();

  @override
  Future<String?> read(String key) async {
    await _init();
    return HomeWidget.getWidgetData<String>(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await _init();
    await HomeWidget.saveWidgetData<String>(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await _init();
    await HomeWidget.saveWidgetData<String>(key, null);
  }

  @override
  Future<void> reload() async {
    await _init();
    if (Platform.isAndroid) {
      for (final provider in WidgetKeys.androidProviders) {
        await HomeWidget.updateWidget(qualifiedAndroidName: provider);
      }
    } else if (Platform.isIOS) {
      for (final kind in WidgetKeys.iosKinds) {
        await HomeWidget.updateWidget(iOSName: kind);
      }
    }
  }

  @override
  Future<int> installed() async {
    await _init();
    return (await HomeWidget.getInstalledWidgets()).length;
  }

  /// Android: deletes the choice of every widget on a home screen that points
  /// to a panel not in [panelIds], so no server name of a removed panel stays
  /// on the phone. Best effort; a no-op on iOS, where the system keeps the
  /// choice.
  Future<void> removeChoicesOutside(Set<String> panelIds) async {
    if (!Platform.isAndroid) return;
    await _init();
    for (final info in await HomeWidget.getInstalledWidgets()) {
      final id = info.androidWidgetId;
      if (id == null) continue;
      final key = WidgetKeys.config(id);
      final text = await HomeWidget.getWidgetData<String>(key);
      if (text == null) continue;
      try {
        final json = jsonDecode(text);
        final panel = json is Map<Object?, Object?> ? json['panelId'] : null;
        if (panel is String && panelIds.contains(panel)) continue;
      } on FormatException {
        // An unreadable choice shows nothing either way: it goes too.
      }
      await HomeWidget.saveWidgetData<String>(key, null);
    }
  }
}
