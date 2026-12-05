import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import 'app.dart';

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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _registerAssetLicences();
  runApp(const GameplaneApp());
}
