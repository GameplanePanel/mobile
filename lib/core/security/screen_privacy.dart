import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'privacy_channel.dart';

/// Keeps the content of the app out of the phone's app switcher and screen
/// captures while app lock is on.
abstract class ScreenPrivacy {
  Future<void> setSecure({required bool secure});
}

/// [ScreenPrivacy] on a small channel to `MainActivity`, which sets or
/// clears `FLAG_SECURE` on the window. Android only: iOS covers the content
/// in the app (see `PrivacyCover`), so nothing is asked of the platform.
class PlatformScreenPrivacy implements ScreenPrivacy {
  const PlatformScreenPrivacy();

  static const MethodChannel _channel = MethodChannel(privacyChannelName);

  @override
  Future<void> setSecure({required bool secure}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSecure', secure);
    } on Object {
      // The flag is a bonus on top of the in-app cover.
    }
  }
}
