import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Remembers which panel the app shows, as its panel id in one small file in
/// app-private storage (next to `panels/`, never in a backup: see
/// specs.md "Storage").
class CurrentPanelFile {
  CurrentPanelFile({this._root});

  final Directory? _root;

  Future<File> _file() async {
    final base = _root ?? await getApplicationSupportDirectory();
    return File(p.join(base.path, 'current_panel'));
  }

  Future<String?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    final id = (await file.readAsString()).trim();
    return id.isEmpty ? null : id;
  }

  Future<void> write(String? panelId) async {
    final file = await _file();
    if (panelId == null) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.parent.create(recursive: true);
    await file.writeAsString(panelId, flush: true);
  }
}
