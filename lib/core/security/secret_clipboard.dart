import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'privacy_channel.dart';

/// Copies secrets (a password, a token, a join command): on Android the
/// clip is marked sensitive (`ClipDescription.EXTRA_IS_SENSITIVE`, through
/// the privacy channel of `MainActivity`), so the system hides it in its
/// copy preview; everywhere the clipboard is cleared after [clearAfter] if
/// it still holds that secret.
abstract final class SecretClipboard {
  static const MethodChannel _channel = MethodChannel(privacyChannelName);

  /// How long a copied secret stays on the clipboard.
  static const Duration clearAfter = Duration(seconds: 60);

  static Timer? _timer;

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  /// Puts [text] on the clipboard as a secret.
  static Future<void> copy(String text) async {
    var done = false;
    if (_android) {
      try {
        await _channel.invokeMethod<void>('copySensitive', text);
        done = true;
      } on Object {
        done = false;
      }
    }
    if (!done) await Clipboard.setData(ClipboardData(text: text));
    _timer?.cancel();
    _timer = Timer(clearAfter, () => unawaited(_clear(text, protected: done)));
  }

  /// [protected]: the clip was made by `copySensitive`, so the channel can
  /// clear it; its `clearSensitive` succeeds without clearing any other.
  static Future<void> _clear(String text, {required bool protected}) async {
    _timer = null;
    if (protected) {
      try {
        await _channel.invokeMethod<void>('clearSensitive');
        return;
      } on Object {
        // Fall back to the plain check below.
      }
    }
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data?.text == text) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } on Object {
      // The clipboard cannot be read now: it is left as it is.
    }
  }
}
