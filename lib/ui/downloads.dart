import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/api/client.dart';
import '../core/api/errors.dart';
import '../core/security/privacy_channel.dart';
import '../features/session/session.dart';
import 'i18n_scope.dart';
import 'page.dart';

const MethodChannel _saveChannel = MethodChannel(privacyChannelName);

bool get _android => defaultTargetPlatform == TargetPlatform.android;

String _safeName(String name) {
  final safe = name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
  return safe.isEmpty ? 'download' : safe;
}

/// A free file named after [name] in [dir].
File _freeFile(Directory dir, String name) {
  final safe = _safeName(name);
  final base = p.basenameWithoutExtension(safe);
  final ext = p.extension(safe);
  var file = File(p.join(dir.path, safe));
  var n = 1;
  while (file.existsSync()) {
    file = File(p.join(dir.path, '$base ($n)$ext'));
    n++;
  }
  return file;
}

/// Where a download is written first. On Android: the app's private cache,
/// from where the system "Save as" screen copies it to the place the user
/// picks (no shared app folder other apps could read). Elsewhere: the
/// app's own Documents (on iOS inside the app's sandbox, shown in the Files
/// app).
Future<File> downloadFile(String name) async {
  final Directory dir;
  if (_android) {
    final cache = await getTemporaryDirectory();
    dir = Directory(p.join(cache.path, 'downloads'));
  } else {
    dir = await getApplicationDocumentsDirectory();
  }
  await dir.create(recursive: true);
  return _freeFile(dir, name);
}

String _mimeFor(String name) => switch (p.extension(name).toLowerCase()) {
  '.yaml' || '.yml' => 'application/yaml',
  '.csv' => 'text/csv',
  '.json' => 'application/json',
  '.txt' || '.log' => 'text/plain',
  '.gz' || '.tgz' => 'application/gzip',
  '.zip' => 'application/zip',
  '.tar' => 'application/x-tar',
  '.pcap' || '.pcapng' => 'application/vnd.tcpdump.pcap',
  _ => 'application/octet-stream',
};

/// Saves what [fetch] writes into a file named after [name], with a toast
/// "Downloading…" then "Saved …" (or the error with Retry). On Android the
/// system "Save as" screen asks where the file goes; closing it saves
/// nothing.
Future<void> runDownload(
  BuildContext context,
  String name,
  Future<void> Function(File out) fetch,
) async {
  final session = SessionScope.read(context);
  final t = I18nScope.of(context);
  showToast(context, t.text('mobile.download.started', args: {'name': name}));
  File? out;
  try {
    out = await downloadFile(name);
    await fetch(out);
    if (!_android) {
      if (context.mounted) {
        showToast(
          context,
          t.text('mobile.download.saved', args: {'path': out.path}),
        );
      }
      return;
    }
    final saved = await _saveChannel.invokeMethod<String>('saveDocument', {
      'path': out.path,
      'name': _safeName(name),
      'mime': _mimeFor(name),
    });
    if (!context.mounted) return;
    showToast(
      context,
      saved == null
          ? t.text('mobile.download.not_saved')
          : t.text('mobile.download.saved_as', args: {'name': _safeName(name)}),
    );
  } on DownloadCancelled {
    // The user stopped it: nothing to say.
  } on PanelException catch (e) {
    await session.handle(e);
    if (context.mounted && e is! SignedOut) {
      showErrorToast(
        context,
        e,
        retry: () {
          // The toast outlives the screen that raised it.
          if (!context.mounted) return;
          unawaited(runDownload(context, name, fetch));
        },
      );
    }
  } on FileSystemException catch (e) {
    if (context.mounted) {
      showToast(
        context,
        t.text('mobile.download.failed', args: {'reason': e.message}),
        error: true,
      );
    }
  } on PlatformException catch (e) {
    if (context.mounted) {
      showToast(
        context,
        t.text('mobile.download.failed', args: {'reason': e.message ?? e.code}),
        error: true,
      );
    }
  } finally {
    // On Android the copy in the cache is not kept.
    final file = out;
    if (_android && file != null) {
      try {
        if (file.existsSync()) file.deleteSync();
      } on FileSystemException {
        // The cache is cleared by the system in time.
      }
    }
  }
}
