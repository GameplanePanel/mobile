import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/security/device_auth.dart';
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
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppSettingsController _settings;
  final DeviceAuth _auth;
  final DateTime Function() _now;

  DeviceLockStatus _status = DeviceLockStatus.available;
  bool _locked = false;
  bool _covered = false;
  bool _authenticating = false;
  bool _notRecognised = false;
  bool _disposed = false;
  DateTime? _leftAt;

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
        _covered = true;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _covered = true;
        _leftAt ??= _now();
      case AppLifecycleState.resumed:
        _covered = false;
        final left = _leftAt;
        _leftAt = null;
        if (left != null &&
            _now().difference(left) >= _settings.settings.lockAfter.duration) {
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
        _status = DeviceLockStatus.noScreenLock;
    }
    _notify();
  }

  /// Turns app lock on after the phone confirmed the owner; false when it
  /// did not (the setting stays off).
  Future<bool> turnOn(AuthPrompt prompt) async {
    if (_authenticating || _status != DeviceLockStatus.available) return false;
    final outcome = await _run(prompt);
    if (outcome == AuthOutcome.noScreenLock) {
      _status = DeviceLockStatus.noScreenLock;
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
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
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
