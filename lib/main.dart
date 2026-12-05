import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'features/widgets/widget_setup.dart';

/// Licence texts that ship as assets (fonts and icons), added to Flutter's
/// registry so the licences screen lists them with the packages.
void _registerAssetLicences() {
  const assets = <String, String>{
    'Geist': 'assets/fonts/Geist-OFL.txt',
    'JetBrains Mono': 'assets/fonts/JetBrainsMono-OFL.txt',
    'Lucide icons': 'assets/licenses/Lucide-ISC.txt',
  };
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(:key, :value) in assets.entries) {
      final String text;
      try {
        text = await rootBundle.loadString(value);
      } on Object {
        continue; // one missing text must not hide the others
      }
      yield LicenseEntryWithLineBreaks(<String>[key], text);
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerAssetLicences();
  // The Android widget picker starts a separate activity to configure a new
  // home-screen widget: it shows the small setup app instead of the app.
  final setupWidgetId = await widgetSetupRequest();
  runApp(
    setupWidgetId == null
        ? const GameplaneApp()
        : WidgetSetupApp(appWidgetId: setupWidgetId),
  );
}
