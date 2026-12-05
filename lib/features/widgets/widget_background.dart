import 'dart:io';

import 'package:workmanager/workmanager.dart';

import '../../core/i18n/language_catalog.dart';
import '../../core/i18n/translator.dart';
import '../../core/storage/app_settings.dart';
import '../../core/storage/panel_store.dart';
import '../settings/app_settings_controller.dart';
import '../settings/language_page.dart';
import 'widget_storage.dart';
import 'widget_sync.dart';

/// Name of the periodic refresh. On iOS it is also the task identifier the
/// app lists in `BGTaskSchedulerPermittedIdentifiers` and registers in
/// `AppDelegate`.
const String widgetRefreshTask = 'io.gameplane.gameplane.widgets.refresh';

/// How often the widgets are asked to refresh (FR-031). Android runs the
/// task at about this interval while the panel is reachable; iOS runs it
/// when the system grants it.
const Duration widgetRefreshEvery = Duration(minutes: 30);

/// The translator of the app language, read the way the app reads it (the
/// chosen language, else the phone's, else the panel's default).
Future<Translator> loadWidgetTranslator() async {
  final settings = AppSettingsController(store: AppSettingsStore());
  try {
    await settings.load(await bundledLanguages());
    return await Translator.load(
      settings.effectiveLanguage(phoneLanguageTags()),
    );
  } finally {
    settings.dispose();
  }
}

/// Entry point of the background isolate that the platform starts for the
/// periodic refresh (WorkManager on Android, `BGAppRefreshTask` on iOS).
@pragma('vm:entry-point')
void widgetCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) => refreshWidgetsInBackground());
}

/// One background refresh: reads every signed-in panel and rewrites the
/// snapshots. With no widget left on a home screen the schedule is
/// cancelled on Android; the app registers it again at its next start. iOS
/// keeps its schedule: it cannot always count the widgets, and the system
/// runs the task rarely anyway.
Future<bool> refreshWidgetsInBackground() async {
  try {
    final sync = WidgetSync(store: PanelStore(), storage: HomeWidgetStorage());
    final found = await sync.refreshAll(
      translator: await loadWidgetTranslator(),
    );
    if (found == 0 && !Platform.isIOS) {
      await Workmanager().cancelByUniqueName(widgetRefreshTask);
    }
    return true;
  } on Object {
    return false;
  }
}

/// Starts the periodic refresh (replacing an older schedule). Safe to call
/// at every start of the app.
Future<void> scheduleWidgetRefresh() async {
  try {
    await Workmanager().initialize(widgetCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      widgetRefreshTask,
      widgetRefreshTask,
      frequency: widgetRefreshEvery,
      initialDelay: widgetRefreshEvery,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  } on Object {
    // No background scheduling on this build (a test, or a platform without
    // it): the widgets still refresh when the app opens.
  }
}
