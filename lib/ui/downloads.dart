import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/api/errors.dart';
import '../features/session/session.dart';
import 'i18n_scope.dart';
import 'page.dart';

/// Where a download is saved: the app's Downloads folder (on Android the
/// app's own folder under `Android/data`, on iOS the app's Documents,
/// shown in the Files app), with a free name based on [name].
Future<File> downloadFile(String name) async {
  Directory? dir;
  try {
    dir = await getDownloadsDirectory();
  } on UnsupportedError {
    dir = null;
  }
  dir ??= await getApplicationDocumentsDirectory();
  await dir.create(recursive: true);
  final safe = name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
  final base = p.basenameWithoutExtension(safe);
  final ext = p.extension(safe);
  var file = File(p.join(dir.path, safe.isEmpty ? 'download' : safe));
  var n = 1;
  while (file.existsSync()) {
    file = File(p.join(dir.path, '$base ($n)$ext'));
    n++;
  }
  return file;
}

/// Saves what [fetch] writes into a new file named after [name], with a
/// toast "Downloading…" then "Saved to …" (or the error with Retry).
Future<File?> runDownload(
  BuildContext context,
  String name,
  Future<void> Function(File out) fetch,
) async {
  final session = SessionScope.read(context);
  final t = I18nScope.of(context);
  showToast(context, t.text('mobile.download.started', args: {'name': name}));
  try {
    final out = await downloadFile(name);
    await fetch(out);
    if (context.mounted) {
      showToast(
        context,
        t.text('mobile.download.saved', args: {'path': out.path}),
      );
    }
    return out;
  } on PanelException catch (e) {
    await session.handle(e);
    if (context.mounted && e is! SignedOut) {
      showErrorToast(
        context,
        e,
        retry: () => unawaited(runDownload(context, name, fetch)),
      );
    }
    return null;
  } on FileSystemException catch (e) {
    if (context.mounted) {
      showToast(
        context,
        t.text('mobile.download.failed', args: {'reason': e.message}),
        error: true,
      );
    }
    return null;
  }
}
