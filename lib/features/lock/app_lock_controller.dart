import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

import '../../core/security/device_auth.dart';
import '../../core/security/screen_privacy.dart';
import '../settings/app_settings_controller.dart';

/// Decides when the app is locked and runs the phone's unlock (FR-012).
///
/// The app starts locked when app lock is on. It locks again when it comes
/// back to the front after being out of sight for the chosen time (leaving
/// it is enough for "Leaving the app"). While the phone's unlock sheet is up
/// the app lifecycle is ignored. When the phone has no screen lock the
/// setting cannot be enforced, so the app stays open (and Settings says
/// why); it is enforced again once the phone gets one.
class AppLockController extends ChangeNotifier with WidgetsBindingObserver {
  AppLockController({
    required this._settings,
    required this._auth,
    ScreenPrivacy? privacy,
    DateTime Function()? now,
  }) : _privacy = privacy ?? const PlatformScreenPrivacy(),
       _now = now ?? DateTime.now;

  final AppSettingsController _settings;
  final DeviceAuth _auth;
  final ScreenPrivacy _privacy;
  final DateTime Function() _now;

  DeviceLockStatus _status = DeviceLockStatus.available;
  bool _locked = false;
  bool _covered = false;
  bool _authenticating = false;
  bool _notRecognised = false;
  bool _disposed = false;
  bool? _secure;
  DateTime? _leftAt;
  Stopwatch? _away;

  DeviceLockStatus get status => _status;

  /// App lock is on and the phone can enforce it.
  bool get enabled =>
      _settings.settings.appLock && _status == DeviceLockStatus.available;

  /// The lock screen is up.
  bool get locked => enabled && _locked;

  /// The app is out of the front (app switcher): hide its content.
  bool get covered => enabled && _covered && !_locked;

  /// The last try was not accepted.
  bool get notRecognised => _notRecognised;

  bool get authenticating => _authenticating;

  /// Reads the phone's lock state and starts locked when app lock is on.
  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    _status = await _auth.status();
    _locked = _settings.settings.appLock;
    _notify();
  }

  Future<void> refreshStatus() async {
    final status = await _auth.status();
    if (status == _status) return;
    _status = status;
    _notify();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authenticating) return;
    switch (state) {
      case AppLifecycleState.inactive:
        // On Android this is also split-screen and the notification shade,
        // where the app stays in use: only hidden/paused cover it there.
        if (defaultTargetPlatform != TargetPlatform.android) {
          _covered = true;
        }
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _covered = true;
        _leftAt ??= _now();
        _away ??= Stopwatch()..start();
      case AppLifecycleState.resumed:
        _covered = false;
        final left = _leftAt;
        final away = _away;
        _leftAt = null;
        _away = null;
        away?.stop();
        // The longer of the monotonic and the wall clock counts: a clock set
        // back cannot shorten the time away, and a monotonic clock that
        // stops while the phone sleeps cannot either.
        final gone = left == null || away == null
            ? null
            : _longer(away.elapsed, _now().difference(left));
        if (gone != null && gone >= _settings.settings.lockAfter.duration) {
          _locked = true;
          _notRecognised = false;
        }
        // The phone's lock may have been set or removed meanwhile.
        unawaited(refreshStatus());
      case AppLifecycleState.detached:
        break;
    }
    _notify();
  }

  static Duration _longer(Duration a, Duration b) => a > b ? a : b;

  /// Asks the phone to unlock the app.
  Future<void> unlock(AuthPrompt prompt) async {
    if (_authenticating || !locked) return;
    final outcome = await _run(prompt);
    switch (outcome) {
      case AuthOutcome.success:
        _locked = false;
        _notRecognised = false;
      case AuthOutcome.failed:
        _notRecognised = true;
      case AuthOutcome.canceled:
        break;
      case AuthOutcome.noScreenLock:
        // A failed sheet is not proof that the phone has no lock: ask again
        // and only stop enforcing when the phone itself says so.
        final status = await _auth.status();
        if (status == DeviceLockStatus.noScreenLock) {
          _status = status;
        } else {
          _notRecognised = true;
        }
    }
    _notify();
  }

  /// Turns app lock on after the phone confirmed the owner; false when it
  /// did not (the setting stays off).
  Future<bool> turnOn(AuthPrompt prompt) async {
    if (_authenticating || _status != DeviceLockStatus.available) return false;
    final outcome = await _run(prompt);
    if (outcome == AuthOutcome.noScreenLock) {
      final status = await _auth.status();
      if (status == DeviceLockStatus.noScreenLock) {
        _status = status;
      }
    }
    if (outcome != AuthOutcome.success) {
      _notify();
      return false;
    }
    _locked = false;
    await _settings.setAppLock(true);
    _notify();
    return true;
  }

  Future<void> turnOff() async {
    _locked = false;
    await _settings.setAppLock(false);
    _notify();
  }

  Future<AuthOutcome> _run(AuthPrompt prompt) async {
    _authenticating = true;
    _notify();
    try {
      return await _auth.authenticate(prompt);
    } finally {
      _authenticating = false;
      _leftAt = null;
      _away = null;
    }
  }

  void _notify() {
    if (_disposed) return;
    // The window is kept out of the app switcher and screenshots (Android)
    // exactly while app lock is enforced.
    if (_secure != enabled) {
      _secure = enabled;
      unawaited(_privacy.setSecure(secure: enabled));
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Gives the [AppLockController] to the tree.
class AppLockScope extends InheritedNotifier<AppLockController> {
  const AppLockScope({
    required AppLockController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static AppLockController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppLockScope>();
    assert(scope != null, 'no AppLockScope above this widget');
    return scope!.notifier!;
  }

  static AppLockController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppLockScope>();
    assert(scope != null, 'no AppLockScope above this widget');
    return scope!.notifier!;
  }
}
